import SwiftUI

/// Sheet for adding or editing a connection. The user pastes the full
/// authenticated startup link printed by the Harness CLI, adds a remark, and
/// can test the port and web response before saving.
struct ConnectionEditorView: View {
    enum Mode: Identifiable {
        case add
        case edit(HarnessConnection)
        var id: String {
            switch self {
            case .add: return "add"
            case .edit(let connection): return connection.id.uuidString
            }
        }
    }

    let mode: Mode

    @EnvironmentObject private var store: ConnectionStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var url: String = ""
    @State private var isTesting = false
    @State private var testResult: ConnectionTestResult?
    @State private var hasAppeared = false

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var canSave: Bool {
        !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        let navTitle: LocalizedStringKey = isEditing ? "connection.edit" : "connections.add"
        NavigationStack {
            Form {
                Section {
                    TextField("connection.name.placeholder", text: $name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("connection.url.placeholder", text: $url, axis: .vertical)
                        .lineLimit(2...4)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.callout.monospaced())
                } header: {
                    Text("connection.editor.section.info")
                } footer: {
                    Text("connection.editor.section.info.footer")
                }

                Section {
                    Button {
                        runTest()
                    } label: {
                        HStack {
                            Label("connection.test", systemImage: "network")
                            Spacer()
                            if isTesting {
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .disabled(isTesting || !canSave)

                    if let testResult {
                        testResultRows(testResult)
                    }
                } header: {
                    Text("connection.editor.section.test")
                }
            }
            .navigationTitle(navTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("connection.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("connection.save") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                guard !hasAppeared else { return }
                hasAppeared = true
                if case .edit(let connection) = mode {
                    name = connection.name
                    url = connection.url
                }
            }
        }
    }

    // MARK: - Actions

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? String(localized: "connection.untitled") : trimmedName

        switch mode {
        case .add:
            store.add(name: finalName, url: url)
        case .edit(let existing):
            var updated = existing
            updated.name = finalName
            updated.url = url
            store.update(updated)
        }
        dismiss()
    }

    private func runTest() {
        let probe = HarnessConnection(name: name, url: url)
        isTesting = true
        testResult = nil
        Task {
            let result = await ConnectionTester.test(probe)
            await MainActor.run {
                testResult = result
                isTesting = false
            }
        }
    }

    // MARK: - Result rows

    @ViewBuilder
    private func testResultRows(_ result: ConnectionTestResult) -> some View {
        LabeledContent("connection.test.port") {
            statusDot(result.portStatus == .ok,
                      ok: String(localized: "connection.test.port.ok"),
                      fail: String(localized: "connection.test.port.fail"))
        }
        LabeledContent("connection.test.web") {
            statusDot(result.webStatus == .ok,
                      ok: String(localized: "connection.test.web.ok"),
                      fail: String(localized: "connection.test.web.fail"))
        }
        if let code = result.httpStatusCode {
            LabeledContent("connection.test.http") {
                Text(verbatim: String(code))
            }
        }
    }

    @ViewBuilder
    private func statusDot(_ isOk: Bool, ok: String, fail: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: isOk ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(isOk ? .green : .red)
            Text(verbatim: isOk ? ok : fail)
                .foregroundStyle(isOk ? .green : .red)
        }
    }
}