import SwiftUI
import UIKit

/// Presents one connection full-screen. The web view fills the available area
/// and respects the system safe area; a swipe from the left edge returns to
/// the connection list without adding any persistent chrome.
struct HarnessWebViewContainer: View {
    let connection: HarnessConnection
    @EnvironmentObject private var store: ConnectionStore
    @StateObject private var model = HarnessWebModel()

    var body: some View {
        HarnessWebView(urlString: connection.normalizedURL,
                       connectionID: connection.id,
                       model: model)
            .background(Color(.systemBackground))
            .overlay(alignment: .leading) {
                // Invisible edge strip: swipe right from the left edge to go back.
                Color.clear
                    .frame(width: 24)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onEnded { value in
                                if value.translation.width > 60,
                                   abs(value.translation.height) < 90 {
                                    store.close()
                                }
                            }
                    )
            }
            .overlay {
                if model.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .padding(10)
                        .background(.thinMaterial, in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 4)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if let error = model.loadError {
                    loadErrorBanner(error)
                }
            }
            .statusBarHidden(false)
    }

    // MARK: - Load error

    private func loadErrorBanner(_ error: Error) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark")
                .font(.title2)
            Text("web.error.title")
                .font(.headline)
            Text(verbatim: error.localizedDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack {
                Button("web.error.retry") {
                    model.loadError = nil
                    model.webView?.reload()
                }
                .buttonStyle(.borderedProminent)

                Button("web.error.back") {
                    store.close()
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding()
    }
}