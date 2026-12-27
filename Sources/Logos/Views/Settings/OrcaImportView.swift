import LogosOrcaImport
import SwiftUI

/// The preview of an import from Orca (#130): what would change, what stays behind, and the
/// button that applies the selected part.
struct OrcaImportView: View {
    let model: OrcaImportModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
                .padding()
        }
        .dialogFrame(.orcaImport)
        .task {
            let home = Self.orcaHome(for: CommandLine.arguments)
            await model.load { try OrcaSettings.read(home: home) }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView("Reading Orca's settings…")
        case .failed(let message):
            ContentUnavailableView(
                "Nothing was imported", systemImage: "exclamationmark.triangle",
                description: Text(message))
        case .leftBehind(let files, let backups):
            ContentUnavailableView(
                "The import did not finish", systemImage: "exclamationmark.triangle",
                description: Text("These files could not be put back and hold imported values, which take effect at the next launch: \(files.joined(separator: ", ")). They are in ~/Library/Application Support/Logos, and what they held before is beside them\(backups.isEmpty ? "." : ": \(backups.joined(separator: ", ")).")"))
        case .applied(let count):
            Form {
                Section {
                    Label(
                        count == 0 ? "Nothing was imported"
                            : count == 1 ? "Imported 1 setting" : "Imported \(count) settings",
                        systemImage: "checkmark.circle")
                        .font(.headline)
                    Text(count == 0
                        ? "The settings of Logos and Orca are as they were."
                        : "You can change them in Settings at any time. Orca was not changed.")
                        .foregroundStyle(.secondary)
                }
                report
            }
            .formStyle(.grouped)
        case .preview:
            preview
        }
    }

    private var preview: some View {
        Form {
            Section {
                ForEach(model.changes) { change in
                    OrcaImportChangeRow(
                        title: change.title, current: change.current, new: change.new,
                        note: change.note, isRisky: change.id == .permissionBypass,
                        isSelected: Binding(
                            get: { change.isSelected },
                            set: { model.select(change.id, $0) }))
                }
            } header: {
                Text("Changes")
            } footer: {
                if model.changes.isEmpty {
                    Text("Logos already has everything it can take from Orca.")
                }
            }

            report
        }
        .formStyle(.grouped)
    }

    /// What stays behind, before and after applying.
    @ViewBuilder
    private var report: some View {
        if !model.skipped.isEmpty {
            Section("Not imported") {
                ForEach(model.skipped, id: \.self) { item in
                    LabeledContent {
                        Text(item.reason)
                    } label: {
                        Text(verbatim: item.name).monospaced()
                    }
                    .font(.callout)
                }
            }
        }

        if !model.otherSettings.isEmpty {
            Section {
                DisclosureGroup(otherSettingsTitle) {
                    Text(verbatim: model.otherSettings.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var otherSettingsTitle: String {
        let count = model.otherSettings.count
        return count == 1
            ? "1 setting for a feature Logos does not have"
            : "\(count) settings for features Logos does not have"
    }

    private var footer: some View {
        HStack {
            Text("Orca's own settings, tokens and cookies are left alone.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if model.phase == .preview {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Import") { model.apply() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("logos.orcaImport.apply")
            } else {
                Button("Close") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    /// The home folder Orca is looked for in. A UI test points this at a made-up Orca, with
    /// `--orca-home <path>`, which counts only together with `--ui-testing`.
    static func orcaHome(for arguments: [String]) -> URL {
        guard arguments.contains("--ui-testing"),
              let option = arguments.firstIndex(of: "--orca-home"),
              option + 1 < arguments.count
        else { return FileManager.default.homeDirectoryForCurrentUser }
        return URL(fileURLWithPath: arguments[option + 1])
    }
}

private struct OrcaImportChangeRow: View {
    let title: String
    let current: String
    let new: String
    let note: String?
    let isRisky: Bool
    @Binding var isSelected: Bool

    var body: some View {
        Toggle(isOn: $isSelected) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text("\(current) → \(new)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if let note {
                    Label(note, systemImage: isRisky ? "exclamationmark.triangle.fill" : "info.circle")
                        .font(.caption)
                        .foregroundStyle(isRisky ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                }
            }
        }
        .toggleStyle(.checkbox)
    }
}
