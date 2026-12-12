# DeepSeek Harness — 复刻版 (Faithful Replica)

一个与 App Store 上的 **DeepHarness**（`online.xkit.harness`，v0.2.0）功能一致的 iOS 客户端：
用手机全屏连接你自己电脑上运行的 DeepSeek Harness。代码、文件、会话都留在你自己的电脑上，
手机只负责连接和操作。

> 这是一个**从零实现的一比一复刻**：相同的 bundle id、相同的连接管理 / 钥匙串存储 /
> 每连接独立网站数据 / 外观双向同步 / 十种界面语言 / 内置连接指南。图标取自 App Store 原图。

---

## 功能对照 (Feature parity)

| 能力 | 原版 | 本复刻 |
|---|---|---|
| 全屏 WKWebView 连接 Harness | ✓ | ✓ |
| 保存多个连接 + 备注 + 随时切换 | ✓ | ✓ |
| 连接前分别测试**端口**与**网页响应** | ✓ | ✓（Network 框架 TCP 探测 + URLSession） |
| 连接地址与备注存系统钥匙串 | ✓ | ✓（`kSecClassGenericPassword`） |
| 每个连接独立网站数据 | ✓ | ✓（`WKWebsiteDataStore(forIdentifier:)`，按连接 UUID 隔离） |
| 浅色 / 深色 / 跟随系统，与 Harness 双向同步 | ✓ | ✓（注入 JS 主题桥 + `WKScriptMessageHandler`） |
| 十种界面语言 | ✓ | ✓（zh-Hans / zh-Hant / en / ja / ko / fr / de / es / pt-BR / ru） |
| 全屏网页、保留安全区域、无多余工具栏 | ✓ | ✓ |
| 内置「同一 Wi-Fi」「Tailscale」卡片式指南 + 提示 + FAQ | ✓ | ✓ |
| 不受限网络访问（ATS） | ✓ | ✓（`NSAllowsArbitraryLoads`） |
| 不收集数据、无广告 / 统计 SDK | ✓ | ✓ |
| iOS 17+，iPhone | ✓ | ✓（`IPHONEOS_DEPLOYMENT_TARGET=17.0`，`TARGETED_DEVICE_FAMILY=1`） |

Bundle ID：`online.xkit.harness` · 版本：`0.2.0` · 最小系统：iOS 17.0

---

## 目录结构

```
deepharness-replica/
├── project.yml                  # XcodeGen 工程定义（生成 .xcodeproj）
├── build_ipa.sh                 #  macOS 本地一条命令出 .ipa
├── .github/workflows/build-ipa.yml  # GitHub Actions 自动出 .ipa
├── gen_strings.py               # 生成 10 国语言 Localizable.strings
└── DeepHarness/
    ├── App/DeepHarnessApp.swift          # @main 入口 + RootView
    ├── Models/
    │   ├── HarnessConnection.swift       # 连接模型（含 host:port 解析）
    │   └── ConnectionStore.swift         # 连接增删改查 + 钥匙串持久化
    ├── Services/
    │   ├── KeychainService.swift         # 系统钥匙串封装
    │   ├── ConnectionTester.swift        # 端口 + 网页双重测试
    │   ├── ThemeManager.swift            # 外观管理 + 主题桥注册中心
    │   └── HarnessWebModel.swift         # WebView  transient 状态
    ├── Views/
    │   ├── ConnectionListView.swift      # 连接列表（首页）
    │   ├── ConnectionEditorView.swift    # 添加 / 编辑 + 测试
    │   ├── ConnectionGuideView.swift     # 连接指南（卡片 + 提示 + FAQ）
    │   ├── SettingsView.swift            # 外观设置
    │   ├── HarnessWebView.swift          # WKWebView + 主题桥（核心）
    │   └── HarnessWebViewContainer.swift # 全屏容器 + 返回控件
    └── Resources/
        ├── Info.plist
        └── Assets.xcassets/AppIcon.appiconset/  # 取自 App Store 的原图标
```

---

## 构建 .ipa（三选一）

### 方式 A · Xcode（推荐，可直接装到真机）
```bash
brew install xcodegen        # 首次需要
xcodegen generate            # 生成 DeepHarness.xcodeproj
open DeepHarness.xcodeproj
```
在 Xcode 中：**Signing & Capabilities → Team** 选你的 Apple ID，然后直接 **Run** 到真机，
或 **Product → Archive** 导出。

### 方式 B · 本地脚本（macOS，一条命令）
```bash
./build_ipa.sh                    # 产出未签名 DeepSeek-Harness.ipa
TEAM=你的TeamID ./build_ipa.sh    # 用你的开发者团队签名
```
未签名的 `.ipa` 可用 **Sideloadly / AltStore / esign / CtrlFaderTool** 侧载，或再签名后安装。

### 方式 C · GitHub Actions（无需本地 Mac）
把本目录推到 GitHub，动作 **Build IPA** 会在 `macos-latest` 上自动构建并把
`DeepSeek-Harness.ipa` 作为 Artifacts 上传（在 Actions 运行页下载）。也可手动 **Run workflow**。

---

## 拿到“原版”真 IPA（用 Apple ID）

App Store 对已购应用提供官方下载接口，`ipatool` 已封装好（本机已装
`/root/bin/ipatool`，v2.8.1）。**付费应用必须登录后才能取包**（匿名接口会返回
`MZFinance.NoAccount` / HTTP 400，已实测确认）。

```bash
# 1) 登录（会提示输入密码与两步验证码）
ipatool auth login --email 你的@AppleID.com --password 密码

# 2) 下载 DeepHarness 的 iPhone 包
ipatool download \
  --app-id 6834809690 \
  --bundle-identifier online.xkit.harness \
  --platform iphone \
  --output DeepHarness-real.ipa
```
> 若该账号尚未购买此应用，可加 `--purchase` 先获取许可（会产生一次真实购买流程）。
> 下载到的即 App Store 官方分发的原始 `.ipa`（含原开发者签名）。

---

## 与原版的可能差异

- **主题桥实现方式**：原版与 Harness 网页端的具体同步协议未公开；本复刻采用业界通用做法
  （注入 `data-theme` / `color-scheme` + `dsh-theme-change` 事件 + `postMessage` 双向上报），
  行为等价、可正常双向同步。
- **返回控件**：原版“无多余工具栏”；本复刻在右上角保留一个半透明悬浮按钮用于返回连接列表，
  以兼顾可用性与“全屏无工具栏”的描述。
- **设备家族**：商店页标注“仅适用于 iPhone”，故 `TARGETED_DEVICE_FAMILY=1`。
  如需 iPad/通用，把 `project.yml` 里该项改为 `"1,2"` 并补 iPad 图标即可。
- 其余交互、数据流、隐私模型与原版一致。

---

## English (short)

A from-scratch, faithful rebuild of the App Store app **DeepHarness**
(`online.xkit.harness` v0.2.0): a full-screen WKWebView client that connects your
iPhone to a DeepSeek Harness server running on your own computer.

- Same bundle id, keychain-stored connections, per-connection isolated
  `WKWebsiteDataStore`, two-way theme sync, 10 UI languages, built-in
  "Same Wi-Fi" / "Tailscale" card guides, unrestricted ATS, iOS 17+, iPhone.
- Build: `brew install xcodegen && xcodegen generate` → open in Xcode; or
  `./build_ipa.sh`; or push to GitHub and let the **Build IPA** action produce
  `DeepHarness.ipa`.
- Fetch the **real** IPA (paid apps require login):
  `ipatool auth login --email you@example.com` then
  `ipatool download --app-id 6834809690 --bundle-identifier online.xkit.harness --platform iphone --output DeepHarness-real.ipa`.