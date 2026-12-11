import SwiftUI

@main
struct DeepHarnessApp: App {
    @StateObject private var store = ConnectionStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(ThemeManager.shared)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: ConnectionStore
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        Group {
            if let connection = store.activeConnection {
                HarnessWebViewContainer(connection: connection)
                    .transition(.opacity)
            } else {
                ConnectionListView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.activeConnectionID)
        .preferredColorScheme(theme.colorScheme)
    }
}