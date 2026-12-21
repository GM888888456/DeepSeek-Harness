import SwiftUI
import UIKit
import WebKit

/// Full-screen WKWebView for one Harness connection.
///
/// Key behaviours reproduced from the original app:
/// - Each connection gets its own persistent `WKWebsiteDataStore`, so login
///   state and site data never leak between connections.
/// - The view is full-screen but respects the system safe area.
/// - A two-way theme bridge keeps the phone and the desktop Harness in sync.
struct HarnessWebView: UIViewRepresentable {
    let urlString: String
    let connectionID: UUID
    @ObservedObject var model: HarnessWebModel
    @EnvironmentObject var theme: ThemeManager

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model, connectionID: connectionID)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()

        // Isolated, persistent website data per connection. Each connection's
        // UUID maps to its own on-disk data store, so login state and site data
        // never leak between connections.
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: connectionID)
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.userContentController.add(context.coordinator, name: "harnessTheme")
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.bridgeScript,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true))

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.backgroundColor = .systemBackground
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = true

        context.coordinator.webView = webView
        model.attach(webView)

        // Native -> web: push every appearance change into the page.
        context.coordinator.themeToken = theme.register { [weak coordinator = context.coordinator] value in
            coordinator?.pushTheme(value)
        }

        if let url = URL(string: urlString) {
            webView.load(URLRequest(url: url))
            context.coordinator.loadedURL = urlString
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        // `updateUIView` runs on every SwiftUI invalidation of this view, so the
        // push itself is value-guarded in the coordinator: only a genuine
        // appearance change reaches the page.
        context.coordinator.pushTheme(theme.appearance.bridgeValue)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        let model: HarnessWebModel
        let connectionID: UUID
        weak var webView: WKWebView?
        var loadedURL: String?
        var themeToken: ThemeManager.BridgeToken?
        /// Last value actually handed to the page. Re-pushing the same value
        /// would make the page echo it straight back, so it is suppressed.
        private var lastPushedTheme: String?
        /// False until the page has finished its first load. The bridge script
        /// only exists in the page from then on, so an earlier push would be a
        /// no-op that also starts the WebContent process for nothing.
        private var pageReady = false

        init(model: HarnessWebModel, connectionID: UUID) {
            self.model = model
            self.connectionID = connectionID
        }

        // MARK: Theme bridge (web -> native)

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard message.name == "harnessTheme",
                  let body = message.body as? [String: Any],
                  let value = body["theme"] as? String else { return }
            Task { @MainActor in
                ThemeManager.shared.applyRemoteAppearance(value)
            }
        }

        // MARK: Theme bridge (native -> web)

        func pushTheme(_ value: String) {
            guard pageReady, let webView else { return }
            guard value != lastPushedTheme else { return }
            lastPushedTheme = value
            let js = "window.__dshApplyTheme && window.__dshApplyTheme(\"\(value)\");"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }

        func teardown() {
            if let themeToken {
                ThemeManager.shared.unregister(themeToken)
            }
            webView?.configuration.userContentController
                .removeScriptMessageHandler(forName: "harnessTheme")
            model.detach()
        }

        // MARK: WKNavigationDelegate

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            Task { @MainActor in model.isLoading = true }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // The injected bridge script is live from here on. Marking the page
            // ready here means the `isLoading` change below makes SwiftUI
            // re-evaluate this view, and that `updateUIView` pass performs the
            // one copy of the current appearance the page still needs. (This is
            // also the first time `pushTheme` is allowed to reach the page.)
            pageReady = true
            Task { @MainActor in model.isLoading = false }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            Task { @MainActor in model.isLoading = false; model.loadError = error }
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            Task { @MainActor in model.isLoading = false; model.loadError = error }
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // Keep navigation inside the web view (including same-origin links
            // the Harness UI opens). External schemes are handed to Safari.
            if let url = navigationAction.request.url,
               let scheme = url.scheme,
               !["http", "https", "about", "blob", "data"].contains(scheme.lowercased()),
               navigationAction.targetFrame == nil {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }

    // MARK: - Injected theme bridge

    /// Installed at document-start. It exposes `window.__dshApplyTheme(theme)`
    /// for the native side to drive, and reports any theme change the page makes
    /// back to native through the `harnessTheme` message handler.
    static let bridgeScript = """
    (function () {
      if (window.__dshBridgeInstalled) return;
      window.__dshBridgeInstalled = true;

      function post(theme) {
        try {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.harnessTheme) {
            window.webkit.messageHandlers.harnessTheme.postMessage({ theme: theme });
          }
        } catch (e) {}
      }

      window.__dshApplyTheme = function (theme) {
        try {
          var root = document.documentElement;
          var scheme = (theme === 'system') ? '' : theme;
          // WebKit enqueues the MutationObserver record *before* it compares the
          // old and new attribute value, so re-writing an unchanged value still
          // fires the observer below. Bail out first or the bridge feeds itself.
          if (root.getAttribute('data-theme') === theme &&
              root.getAttribute('data-color-scheme') === theme &&
              (root.style.colorScheme || '') === scheme) {
            return;
          }
          root.setAttribute('data-theme', theme);
          root.setAttribute('data-color-scheme', theme);
          if ((root.style.colorScheme || '') !== scheme) { root.style.colorScheme = scheme; }
          window.dispatchEvent(new CustomEvent('dsh-theme-change', { detail: { theme: theme } }));
          post(theme);
        } catch (e) {}
      };

      function reportInitial() {
        try {
          var root = document.documentElement;
          var t = root.getAttribute('data-theme') || root.getAttribute('data-color-scheme');
          if (!t) {
            t = (window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches) ? 'dark' : 'light';
          }
          if (t) post(t);
        } catch (e) {}
      }

      function startObserver() {
        try {
          var observer = new MutationObserver(function () {
            var t = document.documentElement.getAttribute('data-theme')
                 || document.documentElement.getAttribute('data-color-scheme');
            if (t) post(t);
          });
          // Only the two attributes the bridge itself owns are watched. Adding
          // 'class' and 'style' made every write of our own — including the
          // `root.style.colorScheme` assignment above — re-trigger this
          // observer, which is what kept the JS half of the loop alive.
          observer.observe(document.documentElement, {
            attributes: true, attributeFilter: ['data-theme', 'data-color-scheme']
          });
        } catch (e) {}
        reportInitial();
      }

      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', startObserver);
      } else {
        startObserver();
      }
    })();
    """
}