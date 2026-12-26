import LogoSwitch
import SwiftUI

struct AdvancedSettingsTab: View {
    @Environment(AdvancedSettings.self) private var settings
    /// The arguments as typed. The saved list drops empty lines, which would swallow every
    /// new line if the editor showed that list directly.
    @State private var argumentLines = ""

    var body: some View {
        @Bindable var settings = settings

        Form {
            Section("Claude CLI") {
                TextField(
                    "Path override (leave empty for $PATH lookup)",
                    text: Binding(
                        get: { settings.claudePathOverride ?? "" },
                        set: { settings.claudePathOverride = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .help("If 'which claude' doesn't find the right binary, set its absolute path here. e.g. /opt/homebrew/bin/claude")

                if let path = settings.claudePathOverride {
                    Label(
                        FileManager.default.fileExists(atPath: path) ? "File exists" : "File NOT found at that path",
                        systemImage: FileManager.default.fileExists(atPath: path) ? "checkmark.circle" : "exclamationmark.triangle"
                    )
                    .font(.caption)
                    .foregroundStyle(FileManager.default.fileExists(atPath: path) ? Color.green : Color.red)
                }
            }

            Section("Arguments for claude") {
                TextEditor(text: $argumentLines)
                    .font(.system(.body, design: .monospaced))
                    .frame(height: 64)
                    .accessibilityLabel("Arguments for claude, one per line")
                Text("One argument per line, passed exactly as written. An empty one is \"\", and a line in double quotes is read as a JSON string. Used by sessions you start from now on. Arguments that turn permission prompts off belong in the switch below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Permissions") {
                Toggle(
                    "Skip all permission prompts (dangerous mode)",
                    isOn: $settings.dangerouslySkipPermissions
                )
                .accessibilityIdentifier("logos.settings.dangerousToggle")  // #24 XCUITest query
                Label(
                    "Launches claude with --dangerously-skip-permissions: it runs tools, edits files, and executes commands without asking. Enable only in trusted directories.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(settings.dangerouslySkipPermissions ? Color.orange : Color.secondary)
                Text("Applies to new sessions / after restart.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Gateway") {
                Toggle(
                    "Route accounts through per-account gateways",
                    isOn: $settings.gatewayEnabled
                )
                .accessibilityIdentifier("logos.settings.gatewayToggle")
                Text(
                    "Each account gets its own gateway process, so one account hitting a rate limit cannot throttle another. The main account is not included — it keeps whatever your global ~/.claude/settings.json specifies."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                Label(
                    "Routing through a gateway disables Remote Control, and MCP tool search unless ENABLE_TOOL_SEARCH is set. Both require a direct connection to api.anthropic.com.",
                    systemImage: "info.circle"
                )
                .font(.caption)
                .foregroundStyle(settings.gatewayEnabled ? Color.orange : Color.secondary)
            }

            Section("Logging") {
                Picker("Log level", selection: $settings.logLevel) {
                    ForEach(AdvancedSettings.LogLevel.allCases) { l in
                        Text(l.displayName).tag(l)
                    }
                }
                Text("Logs at: ~/Library/Logs/Logos/")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .dialogFrame(.settings)
        .onAppear { argumentLines = ArgumentLines.text(for: settings.extraArguments) }
        .onChange(of: argumentLines) { _, text in
            // Showing the saved list also ends up here, and must not save it again.
            guard text != ArgumentLines.text(for: settings.extraArguments) else { return }
            let arguments = ArgumentLines.arguments(in: text)
            if arguments != settings.extraArguments { settings.extraArguments = arguments }
        }
        .onChange(of: settings.extraArguments) { _, saved in
            // An import changed the list while this tab was showing it.
            let shown = ArgumentLines.arguments(in: argumentLines)
            if saved != PermissionBypass.separate(from: shown).arguments {
                argumentLines = ArgumentLines.text(for: saved)
            }
        }
    }
}
