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
                         forMainFrameOnly: false))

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
            guard let webView else { return }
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
          root.setAttribute('data-theme', theme);
          root.setAttribute('data-color-scheme', theme);
          root.style.colorScheme = (theme === 'system') ? '' : theme;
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
          observer.observe(document.documentElement, {
            attributes: true, attributeFilter: ['data-theme', 'data-color-scheme', 'class', 'style']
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