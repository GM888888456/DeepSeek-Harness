import Foundation

/// A saved connection to a DeepSeek Harness instance running on the user's
/// own computer. The `url` is the full authenticated startup link printed by
/// the Harness CLI (it contains the host, port and one-time token).
struct HarnessConnection: Identifiable, Codable, Hashable {
    var id: UUID
    /// User-supplied remark, e.g. "我的 Mac" / "My Mac".
    var name: String
    /// Full launch link including token, e.g.
    /// `http://192.168.1.10:8765/?token=abc123#harness`
    var url: String
    var createdAt: Date

    init(id: UUID = UUID(), name: String, url: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.url = url
        self.createdAt = createdAt
    }

    /// Best-effort host:port for connectivity testing.
    var hostPort: (host: String, port: Int)? {
        guard let components = URLComponents(string: normalizedURL) else { return nil }
        guard let host = components.host, !host.isEmpty else { return nil }
        let port = components.port ?? (components.scheme == "https" ? 443 : 80)
        return (host, port)
    }

    var normalizedURL: String {
        var trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return trimmed }
        if !trimmed.contains("://") {
            trimmed = "http://" + trimmed
        }
        return trimmed
    }

    var displayHost: String {
        hostPort?.host ?? normalizedURL
    }

    var displayPort: Int? { hostPort?.port }
}