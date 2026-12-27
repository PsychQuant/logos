import LogosBar
import SwiftUI

struct GeneralSettingsTab: View {
    @Environment(GeneralSettings.self) private var settings
    @Environment(TerminalConfig.self) private var terminal
    @Environment(AdvancedSettings.self) private var advanced
    @Environment(ProjectList.self) private var projects
    @Environment(SharedLogin.self) private var sharedLogin: SharedLogin?
    /// Set while the import sheet is open. Each opening reads Orca again.
    @State private var orcaImport: OrcaImportModel?

    var body: some View {
        @Bindable var settings = settings

        Form {
            Section("Appearance") {
                Picker("Theme", selection: $settings.theme) {
                    ForEach(GeneralSettings.Theme.allCases) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("logos.settings.themePicker")  // #38
            }

            Section("Launch") {
                Toggle("Restore last workspace on launch",
                       isOn: $settings.restoreLastWorkspaceOnLaunch)
            }

            Section("Other apps") {
                Button("Import from Orca…") {
                    orcaImport = OrcaImportModel(
                        general: settings, terminal: terminal, advanced: advanced,
                        projects: projects)
                }
                .accessibilityIdentifier("logos.settings.importFromOrca")
                Text("Shows what would change before anything does.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let sharedLogin { SharedLoginSection(login: sharedLogin) }
        }
        .formStyle(.grouped)
        .dialogFrame(.settings)
        .sheet(item: $orcaImport) { OrcaImportView(model: $0) }
    }
}
