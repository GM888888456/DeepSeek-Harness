import SwiftUI

/// Appearance settings. The choice is persisted and pushed into the embedded
/// Harness web UI so the phone and the desktop stay in sync.
struct SettingsView: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.dismiss) private var dismiss

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("appearance.title", selection: $theme.appearance) {
                        Label("appearance.system", systemImage: "circle.lefthalf.filled")
                            .tag(ThemeManager.Appearance.system)
                        Label("appearance.light", systemImage: "sun.max.fill")
                            .tag(ThemeManager.Appearance.light)
                        Label("appearance.dark", systemImage: "moon.fill")
                            .tag(ThemeManager.Appearance.dark)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("appearance.title")
                } footer: {
                    Text("appearance.footer")
                }

                Section {
                    LabeledContent("settings.version") {
                        Text(verbatim: appVersion)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("settings.privacy.footer")
                }
            }
            .navigationTitle("settings.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.done") { dismiss() }
                }
            }
        }
    }
}