import SwiftUI
import UIKit

/// Presents one connection full-screen. The web view fills the available area
/// and respects the system safe area; a small translucent control returns to
/// the connection list without adding a persistent toolbar.
struct HarnessWebViewContainer: View {
    let connection: HarnessConnection
    @EnvironmentObject private var store: ConnectionStore
    @StateObject private var model = HarnessWebModel()
    @State private var showControl = false

    var body: some View {
        HarnessWebView(urlString: connection.normalizedURL,
                       connectionID: connection.id,
                       model: model)
            .background(Color(.systemBackground))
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
            .overlay(alignment: .topTrailing) {
                controlButton
            }
            .overlay {
                if let error = model.loadError {
                    loadErrorBanner(error)
                }
            }
            .statusBarHidden(false)
    }

    // MARK: - Floating control

    private var controlButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { showControl.toggle() }
        } label: {
            Image(systemName: showControl ? "xmark" : "slider.horizontal.3")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(.black.opacity(0.35), in: Circle())
        }
        .padding(.trailing, 12)
        .padding(.top, 6)
        .accessibilityLabel(String(localized: "web.control.toggle"))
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