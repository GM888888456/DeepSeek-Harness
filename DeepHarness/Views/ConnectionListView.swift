import SwiftUI

/// The home screen: a list of saved Harness connections. Tapping one opens it
/// full-screen; the toolbar adds connections and opens the guides/settings.
struct ConnectionListView: View {
    @EnvironmentObject private var store: ConnectionStore
    @EnvironmentObject private var theme: ThemeManager

    @State private var showingAddSheet = false
    @State private var editingConnection: HarnessConnection?
    @State private var showingGuide = false
    @State private var showingSettings = false
    @State private var testingID: UUID?
    @State private var testResult: ConnectionTestResult?
    @State private var showingTestResult = false

    var body: some View {
        NavigationStack {
            Group {
                if store.connections.isEmpty {
                    emptyState
                } else {
                    connectionList
                }
            }
            .navigationTitle("connections.title")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingGuide = true
                    } label: {
                        Image(systemName: "questionmark.circle")
                    }
                    .accessibilityLabel(String(localized: "guide.title"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(String(localized: "connections.add"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "circle.lefthalf.filled")
                    }
                    .accessibilityLabel(String(localized: "settings.title"))
                }
            }
            .sheet(isPresented: $showingAddSheet) {
                ConnectionEditorView(mode: .add)
            }
            .sheet(item: $editingConnection) { connection in
                ConnectionEditorView(mode: .edit(connection))
            }
            .sheet(isPresented: $showingGuide) {
                ConnectionGuideView()
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .alert(isPresented: $showingTestResult) {
                Alert(
                    title: Text("connection.test.result.title"),
                    message: Text(verbatim: testResultMessage),
                    dismissButton: .default(Text("common.ok"))
                )
            }
        }
    }

    // MARK: - List

    private var connectionList: some View {
        List {
            ForEach(store.connections) { connection in
                ConnectionRow(connection: connection,
                              isTesting: testingID == connection.id)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        store.open(connection)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.delete(id: connection.id)
                        } label: {
                            Label("connection.delete", systemImage: "trash")
                        }

                        Button {
                            editingConnection = connection
                        } label: {
                            Label("connection.edit", systemImage: "pencil")
                        }
                        .tint(.blue)

                        Button {
                            runTest(connection)
                        } label: {
                            Label("connection.test", systemImage: "network")
                        }
                        .tint(.gray)
                    }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("connections.empty.title")
                .font(.title3.bold())
            Text("connections.empty.body")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                showingAddSheet = true
            } label: {
                Label("connections.add", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)

            Button {
                showingGuide = true
            } label: {
                Text("connections.empty.guide")
                    .font(.footnote)
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Testing

    private func runTest(_ connection: HarnessConnection) {
        testingID = connection.id
        Task {
            let result = await ConnectionTester.test(connection)
            await MainActor.run {
                testResult = result
                testingID = nil
                showingTestResult = true
            }
        }
    }

    private var testResultMessage: String {
        guard let result = testResult else { return "" }
        var message = ""
        switch result.portStatus {
        case .ok: message += "• " + String(localized: "connection.test.port.ok") + "\n"
        case .failed: message += "• " + String(localized: "connection.test.port.fail") + "\n"
        case .unknown: message += "• " + String(localized: "connection.test.unknown") + "\n"
        }
        switch result.webStatus {
        case .ok:
            if let code = result.httpStatusCode {
                message += "• " + String(localized: "connection.test.web.ok") + " (\(code))"
            } else {
                message += "• " + String(localized: "connection.test.web.ok")
            }
        case .failed: message += "• " + String(localized: "connection.test.web.fail")
        case .unknown: message += "• " + String(localized: "connection.test.unknown")
        }
        return message
    }
}

// MARK: - Row

private struct ConnectionRow: View {
    let connection: HarnessConnection
    let isTesting: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "laptopcomputer")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: connection.name.isEmpty
                     ? String(localized: "connection.untitled")
                     : connection.name)
                    .font(.body.weight(.medium))
                Text(verbatim: hostSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if isTesting {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }

    private var hostSubtitle: String {
        if let port = connection.displayPort {
            return "\(connection.displayHost):\(port)"
        }
        return connection.displayHost
    }
}