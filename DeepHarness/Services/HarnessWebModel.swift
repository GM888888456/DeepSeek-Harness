import Foundation
import WebKit

/// Holds transient state for the embedded Harness web view.
@MainActor
final class HarnessWebModel: ObservableObject {
    @Published var isLoading = false
    @Published var loadError: Error?
    @Published var estimatedProgress: Double = 0

    weak var webView: WKWebView?

    func attach(_ webView: WKWebView) { self.webView = webView }
    func detach() { webView = nil }
}