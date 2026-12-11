import Foundation
import Combine

/// Holds the saved connections and the currently active one.
/// Persisted to the system keychain (addresses + remarks), per the app's
/// privacy model: nothing leaves the device except to the user's own computer.
@MainActor
final class ConnectionStore: ObservableObject {
    private static let keychainKey = "harness.connections.v1"

    @Published private(set) var connections: [HarnessConnection] = []
    @Published var activeConnectionID: UUID?

    /// ID of the connection currently displayed full-screen, if any.
    var activeConnection: HarnessConnection? {
        guard let activeConnectionID else { return nil }
        return connections.first { $0.id == activeConnectionID }
    }

    init() {
        load()
    }

    // MARK: - Persistence

    func load() {
        guard let data = KeychainService.load(key: Self.keychainKey),
              let decoded = try? JSONDecoder().decode([HarnessConnection].self, from: data)
        else {
            connections = []
            return
        }
        connections = decoded
    }

    func save() {
        guard let data = try? JSONEncoder().encode(connections) else { return }
        KeychainService.save(data, key: Self.keychainKey)
    }

    // MARK: - Mutations

    @discardableResult
    func add(name: String, url: String) -> HarnessConnection {
        let connection = HarnessConnection(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                           url: url)
        connections.append(connection)
        save()
        return connection
    }

    func update(_ connection: HarnessConnection) {
        guard let index = connections.firstIndex(where: { $0.id == connection.id }) else { return }
        connections[index] = connection
        save()
    }

    func delete(id: UUID) {
        connections.removeAll { $0.id == id }
        if activeConnectionID == id { activeConnectionID = nil }
        save()
    }

    func open(_ connection: HarnessConnection) {
        activeConnectionID = connection.id
    }

    func close() {
        activeConnectionID = nil
    }
}