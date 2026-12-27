import Foundation

/// Turns the two sources of an Orca profile into checked settings.
struct OrcaSettingsReader {

    var stored: OrcaStoredSettings
    var file: OrcaSettingsFile
    var home: URL

    func settings() -> OrcaSettings {
        var result = OrcaSettings()
        readTerminal(into: &result)
        readPalettes(into: &result)
        readLaunch(into: &result)
        readProjects(into: &result)

        let known = Set(OrcaSettingName.allCases.map(\.rawValue))
            .union([OrcaSettingName.commands, OrcaSettingName.arguments, OrcaSettingName.projects])
        let others = Set(stored.names + file.otherNames).subtracting(known).sorted()
        result.notImported += file.otherNames.filter(known.contains).sorted()
            .map { .init(name: $0, reason: .notFromFile) }
        result.notImported += others.filter(OrcaSettingName.canHoldSecrets)
            .map { .init(name: $0, reason: .holdsSecrets) }
        result.otherSettings = others.filter { !OrcaSettingName.canHoldSecrets($0) }
        return result
    }

    /// The value in effect, or nil when there is none or it is not allowed.
    private func value(_ name: OrcaSettingName, _ result: inout OrcaSettings) -> OrcaValue? {
        guard let value = file.value(of: name) ?? stored.values[name.rawValue] else { return nil }
        guard value != .refused else {
            result.notImported.append(.init(name: name.rawValue, reason: .invalidValue))
            return nil
        }
        return value
    }

    private func readTerminal(into result: inout OrcaSettings) {
        result.theme = value(.theme, &result)?.string.flatMap(OrcaSettings.Theme.init)
        result.fontFamilies = Self.families(value(.terminalFontFamily, &result)?.string ?? "")
        result.fontSize = value(.terminalFontSize, &result)?.number
        result.fontWeight = value(.terminalFontWeight, &result)?.number
        if value(.terminalFontWeightBold, &result) != nil {
            result.notImported.append(
                .init(name: "terminalFontWeightBold", reason: .noSeparateBoldWeight))
        }
        result.lineHeight = value(.terminalLineHeight, &result)?.number
        result.cursorStyle = value(.terminalCursorStyle, &result)?.string
            .flatMap(OrcaSettings.CursorStyle.init)
        result.cursorBlinks = value(.terminalCursorBlink, &result)?.bool
        result.cursorOpacity = value(.terminalCursorOpacity, &result)?.number
        result.usesSeparateLightPalette = value(.terminalUseSeparateLightTheme, &result)?.bool
        result.paddingX = value(.terminalPaddingX, &result)?.number
        result.paddingY = value(.terminalPaddingY, &result)?.number
        result.scrollbackRows = value(.terminalScrollbackRows, &result)?.number.map { Int($0) }

        switch value(.terminalMacOptionAsAlt, &result)?.string {
        case "auto": result.optionKey = .automatic
        case "true": result.optionKey = .meta
        case "false": result.optionKey = .characters
        case nil: break
        default:
            result.notImported.append(.init(name: "terminalMacOptionAsAlt", reason: .oneSidedOption))
        }
    }

    /// The names in a CSS font list, without their quotes. A comma inside quotes is part of a
    /// name.
    private static func families(_ list: String) -> [String] {
        var names = [""]
        var quote: Character?
        for character in list {
            if character == quote {
                quote = nil
            } else if quote == nil, "\"'".contains(character) {
                quote = character
            } else if quote == nil, character == "," {
                names.append("")
            } else {
                names[names.count - 1].append(character)
            }
        }
        return names.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func readPalettes(into result: inout OrcaSettings) {
        let custom = OrcaTerminalThemes.custom(value(.terminalCustomThemes, &result)?.list ?? [])
        let dark = overrides(.terminalColorOverrides, &result) ?? [:]
        let ownLight = overrides(.terminalColorOverridesLight, &result)
        var light = ownLight
        let isSplit = value(.terminalColorOverridesSplit, &result)?.bool == true
        // Orca used to have one set of overrides for both slots, and still reads such a
        // profile the way it looked then.
        let sharesDark = light == nil && !isSplit && result.theme != .dark
            && result.usesSeparateLightPalette != false
        if sharesDark { light = dark }
        result.darkPalette = palette(.dark, .terminalThemeDark, custom, overrides: dark, &result)
        result.lightPalette = palette(
            .light, .terminalThemeLight, custom, overrides: light ?? [:], &result)

        let hasColor = { (colors: [String: OrcaValue]) in
            colors.values.contains { OrcaTerminalThemes.color($0) != nil }
        }
        let isDarkUsed = result.darkPalette != nil || sharesDark && result.lightPalette != nil
        if !isDarkUsed, hasColor(dark) {
            result.notImported.append(
                .init(name: "terminalColorOverrides", reason: .colorsWithoutTheme))
        }
        if result.lightPalette == nil, hasColor(ownLight ?? [:]) {
            result.notImported.append(
                .init(name: "terminalColorOverridesLight", reason: .colorsWithoutTheme))
        }
    }

    private func overrides(
        _ name: OrcaSettingName, _ result: inout OrcaSettings
    ) -> [String: OrcaValue]? {
        guard let overrides = value(name, &result)?.object else { return nil }
        let invalid = OrcaPalette.colorNames.filter {
            overrides[$0].map { OrcaTerminalThemes.color($0) == nil } ?? false
        }
        if !invalid.isEmpty {
            result.notImported.append(.init(name: name.rawValue, reason: .invalidColors(invalid.count)))
        }
        return overrides
    }

    private func palette(
        _ slot: OrcaSettings.PaletteSlot, _ name: OrcaSettingName, _ custom: [String: OrcaPalette],
        overrides: [String: OrcaValue], _ result: inout OrcaSettings
    ) -> OrcaPalette? {
        guard let theme = value(name, &result)?.string else { return nil }
        guard !theme.isEmpty else {
            result.slotsWithoutPalette.insert(slot)
            return nil
        }
        guard let palette = OrcaTerminalThemes.builtIn[theme] ?? custom[theme] else {
            let reason = theme.hasPrefix("plugin:")
                ? NotImported.Reason.pluginTheme : .unknownTheme
            result.notImported.append(.init(name: name.rawValue, reason: reason))
            return nil
        }
        return palette.overridden(with: overrides)
    }

    private func readLaunch(into result: inout OrcaSettings) {
        var arguments: [String]?
        if let words = words(stored.command, OrcaSettingName.commands, startsWithProgram: true, &result),
           let program = words.first {
            result.program = program
            if words.count > 1 { arguments = Array(words.dropFirst()) }
        }
        if let words = words(
            stored.arguments, OrcaSettingName.arguments, startsWithProgram: false, &result) {
            result.defaultArguments = words
            arguments = (arguments ?? []) + words
        }
        result.setArguments(arguments)
    }

    private func words(
        _ value: OrcaValue?, _ name: String, startsWithProgram: Bool, _ result: inout OrcaSettings
    ) -> [String]? {
        guard let value else { return nil }
        guard let text = value.string else {
            result.notImported.append(.init(name: name, reason: .invalidValue))
            return nil
        }
        do {
            return try OrcaCommandLine.words(
                in: text, home: home.path, startsWithProgram: startsWithProgram)
        } catch {
            result.notImported.append(.init(name: name, reason: error))
            return nil
        }
    }

    private func readProjects(into result: inout OrcaSettings) {
        var remote = 0, hidden = 0, invalid = 0
        for project in stored.projects {
            if project.isRemote {
                remote += 1
            } else if project.isHidden {
                hidden += 1
            } else if let path = project.path, path.hasPrefix("/") {
                let name = project.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                result.projects.append(OrcaProject(
                    path: path, name: name.isEmpty ? (path as NSString).lastPathComponent : name))
            } else {
                invalid += 1
            }
        }
        for reason in [
            NotImported.Reason.remoteProjects(remote), .hiddenProjects(hidden), .invalidProjects(invalid)
        ] where reason.count != 0 {
            result.notImported.append(.init(name: OrcaSettingName.projects, reason: reason))
        }
    }
}

private extension NotImported.Reason {
    var count: Int {
        switch self {
        case .remoteProjects(let count), .hiddenProjects(let count), .invalidProjects(let count): count
        default: 0
        }
    }
}
