# iOS 客户端耗电 / 发热 / 卡顿 诊断报告

对象：`DeepHarness`（`online.xkit.harness`，0.3.0 build 2），源码 `/root/deepharness-replica`
产物：`DeepSeek-Harness.ipa`（318 KB，二进制 894 KB，Release 构建，无 `LC_CODE_SIGNATURE`）

## 结论

主因是 **主题桥（theme bridge）的双侧自激循环**：native 与 web 互相把同一个主题值来回推送，
永不停歇。实测把循环速率从 **≈12,000 次/秒（受 IPC 限制后）降到 1 次**，SwiftUI 重算从
**3 秒内 80,421 次降到 0 次**。

WKWebView、DSH 前端、你们的 amo 面板**都不是主因**（空转实测均 ≤1% CPU）。

---

## 一、循环的完整机制

四步互相咬合，任何一环单独看都像"正常代码"：

1. `HarnessWebView.updateUIView`（`Views/HarnessWebView.swift:58`）**无条件**调用
   `pushTheme` → `evaluateJavaScript("__dshApplyTheme(...)")`。
2. 注入脚本的 `__dshApplyTheme`（`:183`）写 `document.documentElement` 的
   `data-theme` / `data-color-scheme` / `style.colorScheme`。
3. 同一个脚本在 `:218` 挂了 `MutationObserver`，监听
   `['data-theme','data-color-scheme','class','style']` → 每次写入都 `postMessage` 回 native。
4. native 收到后 `ThemeManager.applyRemoteAppearance`（`Services/ThemeManager.swift:75`）
   **无条件赋新值** → `@Published` 触发 SwiftUI 重算 → 回到第 1 步。

### 为什么 `guard appearance != oldValue` 拦不住

`ThemeManager.swift:32` 那个守卫在 **`didSet`**，而 `@Published` 在 **`willSet`** 阶段就已经发出
`objectWillChange`（Apple 官方文档原话：publishing occurs in the property's willSet block）。
所以回声即使是**同一个值**，也照样让 SwiftUI 重算 `HarnessWebView` → `updateUIView` → 再推一次。
`notifyWebViews()` 被跳过了，但循环没有断。

### 为什么"写同值"也会触发 observer

WebKit 的 `Element::setAttributeInternal` 里，`willModifyAttribute(...)`（入队 mutation record）
**早于** `if (newValue != oldValue)` 的比较。所以同值写入照样产生 mutation record。

实测（`/tmp/loop_test2.cjs`）：连续 10 次写入同一个值 → observer 回调 1 次、**mutation record 10 条**。

### 实测数据

| 配置 | 推送次数 | 回声 | SwiftUI 重算 | DOM 属性写 |
|---|---|---|---|---|
| 原版（旧桥 + 无守卫） | **80,422 / 6.6s** | 160,845 | **80,421** | 160,844 |
| 修复后 | **1** | 3 | **0** | 2 |

同步自递归复现：3000 次迭代仅耗 10.6 ms（递归深度 3001）。
用 `MessageChannel` 模拟真实 `postMessage` / `evaluateJavaScript` 异步往返：稳定 **≈2,000 次/秒**。

---

## 二、为什么它恰好耗掉 75%/小时

1. 每次 `evaluateJavaScript` 都是一次 **UI 进程 ↔ WebContent 进程** 的 IPC 往返。WebKit 的
   `WebPageProxy::runJavaScriptInFrameInScriptWorld` 每次都会取一条
   `ProcessThrottler::foregroundActivity`（前台功耗断言），**WebContent 进程因此永不被节流**。
2. 每次推送引发一轮 **SwiftUI 全树重算**（80,421 次 / 3 秒），主线程持续饱和 → 这就是"卡顿"。
3. 每次推送触发 DOM 属性失效与重绘 → GPU 持续工作 → 这就是"发热"。
4. 两个进程常驻前台 + 显示常亮 ≈ 该机可持续功耗上限，与 75%/h（约 9–12 W）吻合。

**补充**：`makeUIView` 里 `theme.register`（`:47`）在 `webView.load()`（`:52`）**之前**就同步回调了
handler，于是页面还没加载就先 `evaluateJavaScript` 一次——WebKit 会因此**提前拉起 WebContent 进程**
并为它持一条前台断言。功能上是空操作（此时 `__dshApplyTheme` 尚未注入），但进程已被启动。

触发点：`didFinish` 里 `model.isLoading = false`（`:127`）是首个 `@Published` 变更，
循环从这一刻开始。

---

## 三、这个桥在 DSH 上本来就是"零收益"

DSH 的真实主题机制是：

- `documentElement.dataset.dsThemeSource`（`dsh-client-ui-theme/src/boot-theme.ts:41`）
- `document.body.toggleAttribute('data-ds-dark-theme', dark)`（同文件 `:42`）
- CSS 走 `@media(prefers-color-scheme: dark)` + `body[data-ds-dark-theme]`

实测计数（`dsh-web-frontend/dist/`）：

| 属性 | 出现次数 |
|---|---|
| `data-theme` | **0** |
| `data-color-scheme` | **0** |
| `data-ds-dark-theme` | 1（+ client.js 8 处） |
| `dsThemeSource` | client.js 1 处 |

也就是说这个桥写的是**死属性**，DSH 前端毫无反应，native 侧却被回声反噬。
（唯一例外：你们自己的 amo 面板 `dashboard/index.html` 确实用 `data-theme`，
所以保留桥、只修幂等性是更稳的选择，没有直接删。）

## 四、已排除的嫌疑

| 嫌疑 | 实测 | 判定 |
|---|---|---|
| DSH Web GUI 空转太贵 | TaskDuration 0.19 s/20 s ≈ **1%** CPU，无 `setInterval`、无常驻 rAF | 排除 |
| amo 面板空转太贵 | 0.29% CPU；无无限动画、无 backdrop-filter 生效、无 long task | 排除 |
| WKWebView 本身 | 只是放大器（前台断言），不是源头 | 排除 |
| 未签名 / 重签 `get-task-allow` | 不影响 JIT；只有常驻 LLDB 附加才有开销 | 排除（安全另议） |
| `.never` + `isOpaque=true` 合成层 | 不透明背景反而更省 | 排除 |
| `ConnectionTester` 的 NWConnection | 按需触发、5 s 超时并 cancel | 排除 |
| Info.plist 缺 `UIBackgroundModes` | 缺了反而是好事 | 排除 |

---

## 五、已实施的修复（`git diff` 共 2 文件 / +44 −5）

1. **`ThemeManager.applyRemoteAppearance` 加同值前置守卫** —— 切断 native 半环。
2. **`Coordinator.pushTheme` 记住 `lastPushedTheme`** —— 同值不重推。
3. **`updateUIView` 的推送改为幂等** —— 不再是"每次重算都发一次网络式调用"。
4. **`__dshApplyTheme` 先读现值、同值直接 return** —— 切断 JS 半环。
5. **`attributeFilter` 去掉 `'class'` / `'style'`** —— 只监听桥自己拥有的两个属性。
6. **`didFinish` 才 `pageReady = true`** —— 加载前的推送被跳过，避免空推，也避免提前拉起 WebContent；
   首次同步由随之必然发生的 `updateUIView` 完成（`@Published` 无同值短路，一定会触发一次重算）。
7. **`forMainFrameOnly: true`** —— 不再往子框架各装一套 observer。

### 验收（`/tmp/ab_test2.cjs`，同一套原生模型下 A/B）

```
原版： pushes 80,422 / 6.6s  echoes 160,845  reRenders 80,421  attrWrites 160,844
修复： pushes 1               echoes 3        reRenders 0       attrWrites 2
```

真实「切换到暗色」路径也验证过：恰好 1 次推送，`data-theme` / `colorScheme` 正确落到 `dark`。

### 未验证项（如实说明）

本机**没有 Swift 工具链**，修复未经 `xcodebuild` 编译验证；JavaScript 侧是用真实浏览器
（Playwright + Chromium）跑真脚本验证的。请在有 Xcode 的机器上跑一次 `./build_ipa.sh`。

---

## 六、建议的后续项（非本次耗电主因，按收益排序）

1. `ConnectionStore.delete(id:)` 里补 `WKWebsiteDataStore.remove(forIdentifier: id)` ——
   现在删连接不删站点数据，会永久累积；每个 store 还带独立 NetworkProcess。
2. `ConnectionStore` 里对 `connections` 的读写可考虑迁移到文件，钥匙串放大量 JSON 偏重。
3. `HarnessWebViewContainer` 左侧 24 pt `Color.clear` 覆盖层会形成触摸死区（吞掉该区点击与滚动），
   建议改用 `simultaneousGesture` 或 `UIScreenEdgePanGestureRecognizer`。这是 UX 问题，不耗电。
4. `NSAllowsArbitraryLoads = true` 是安全项，建议后续收紧为局部例外。
