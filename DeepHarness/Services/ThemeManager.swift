import SwiftUI
import Combine

/// App-wide appearance: system / light / dark. The choice is persisted and is
/// also pushed into the embedded Harness web UI (and read back from it), so the
/// phone and the desktop stay in sync — see the theme bridge in HarnessWebView.
@MainActor
final class ThemeManager: ObservableObject {
    enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark
        var id: String { rawValue }

        var colorScheme: ColorScheme? {
            switch self {
            case .system: return nil
            case .light: return .light
            case .dark: return .dark
            }
        }

        /// Value handed to the web bridge ("system" | "light" | "dark").
        var bridgeValue: String { rawValue }
    }

    static let shared = ThemeManager()

    private static let defaultsKey = "harness.appearance"

    @Published var appearance: Appearance {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: Self.defaultsKey)
            guard appearance != oldValue else { return }
            notifyWebViews()
        }
    }

    /// Unique handle returned by `register`, used to unregister later.
    final class BridgeToken: Hashable {
        static func == (lhs: BridgeToken, rhs: BridgeToken) -> Bool { lhs === rhs }
        func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
    }

    private var handlers: [BridgeToken: (String) -> Void] = [:]

    var colorScheme: ColorScheme? { appearance.colorScheme }

    private init() {
        let raw = UserDefaults.standard.string(forKey: Self.defaultsKey) ?? Appearance.system.rawValue
        appearance = Appearance(rawValue: raw) ?? .system
    }

    // MARK: - Web bridge

    /// Register a sink that receives the current appearance and every future
    /// change. Returns a token used to unregister.
    @discardableResult
    func register(_ handler: @escaping (String) -> Void) -> BridgeToken {
        let token = BridgeToken()
        handlers[token] = handler
        handler(appearance.bridgeValue)
        return token
    }

    func unregister(_ token: BridgeToken) {
        handlers.removeValue(forKey: token)
    }

    private func notifyWebViews() {
        let value = appearance.bridgeValue
        for handler in handlers.values { handler(value) }
    }

    /// Called from the WKScriptMessageHandler when the Harness page reports its
    /// own theme, so the native UI can follow the desktop (web -> native).
    ///
    /// The echo of a value we just pushed is ignored. `@Published` publishes in
    /// `willSet`, *before* the `didSet` equality guard above can run, so
    /// assigning the same value still emits `objectWillChange` — SwiftUI then
    /// re-evaluates `HarnessWebView`, `updateUIView` pushes again, and the
    /// native half of the bridge closes a self-sustaining loop.
    func applyRemoteAppearance(_ value: String) {
        guard value != appearance.bridgeValue else { return }
        switch value {
        case "light": appearance = .light
        case "dark": appearance = .dark
        case "system": appearance = .system
        default: break
        }
    }
}