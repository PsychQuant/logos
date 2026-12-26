import Foundation
import LogoSwitch
import Observation
import os

@Observable
@MainActor
public final class AdvancedSettings {

    public enum LogLevel: String, CaseIterable, Codable, Identifiable, Sendable {
        case debug, info, warn, error
        public var id: String { rawValue }
        public var displayName: String { rawValue.capitalized }
    }

    @ObservationIgnored private let persistence: SettingsPersistence
    private static let filename = "advanced.json"

    @ObservationIgnored private var _claudePathOverride: String?
    /// Setting this notifies no view: the settings field sets it at every keystroke, and the
    /// terminal restarts `claude` when the path changes. `commit(_:)` does notify.
    public var claudePathOverride: String? {
        get {
            _ = committedLaunches
            return _claudePathOverride
        }
        set {
            let trimmed = newValue?.trimmingCharacters(in: .whitespaces)
            _claudePathOverride = (trimmed?.isEmpty == false) ? trimmed : nil
            save()
            // Log only whether an override is set, never the path (#22 D3).
            Log.settings.notice("claudePathOverride changed — set=\(self._claudePathOverride != nil, privacy: .public)")
        }
    }

    @ObservationIgnored private var _logLevel: LogLevel = .info
    public var logLevel: LogLevel {
        get { _logLevel }
        set {
            _logLevel = newValue
            save()
            Log.settings.notice("logLevel changed — level=\(newValue.rawValue, privacy: .public)")
        }
    }

    private var _dangerouslySkipPermissions: Bool = false
    /// Launch claude with `--dangerously-skip-permissions` (PsychQuant/logos#19).
    /// Opt-in fallback that bypasses ALL permission prompts — default OFF.
    public var dangerouslySkipPermissions: Bool {
        get { _dangerouslySkipPermissions }
        set {
            _dangerouslySkipPermissions = newValue
            save()
            Log.settings.notice("dangerouslySkipPermissions changed — enabled=\(newValue, privacy: .public)")
        }
    }

    private var _extraArguments: [String] = []
    /// Arguments added to every `claude` launch (#130), one entry per argument, so nothing is
    /// ever split or quoted. Arguments that turn permission prompts off are left out:
    /// `dangerouslySkipPermissions` is the only way to ask for that.
    public var extraArguments: [String] {
        get { _extraArguments }
        set {
            _extraArguments = PermissionBypass.separate(from: newValue).arguments
            save()
            // Only the count: arguments can carry paths and prompts (#22 D3).
            Log.settings.notice("extraArguments changed — count=\(self._extraArguments.count, privacy: .public)")
        }
    }

    @ObservationIgnored private var _gatewayEnabled: Bool = true
    /// Route isolated accounts through per-account gateways (spec 2026-07-31).
    /// Default ON. Turning it off makes every account spawn direct, which is the
    /// pre-feature behavior. The system-default (main) account is never routed
    /// either way — its settings come from the global `~/.claude/settings.json`.
    public var gatewayEnabled: Bool {
        get { _gatewayEnabled }
        set {
            _gatewayEnabled = newValue
            save()
            Log.settings.notice("gatewayEnabled changed — enabled=\(newValue, privacy: .public)")
        }
    }

    @ObservationIgnored private var _gatewayCommand: [String]?
    /// Explicit gateway argv. `nil` auto-detects the newest claude-hot-limit proxy.
    /// Stored as argv rather than a shell string so nothing is ever word-split and a
    /// path containing spaces needs no quoting.
    public var gatewayCommand: [String]? {
        get { _gatewayCommand }
        set {
            let cleaned = newValue?.filter { !$0.isEmpty }
            _gatewayCommand = (cleaned?.isEmpty == false) ? cleaned : nil
            save()
            // Log only whether an override is set, never the argv — it carries paths (#22 D3).
            Log.settings.notice("gatewayCommand changed — set=\(self._gatewayCommand != nil, privacy: .public)")
        }
    }

    /// Extra args fed into `ClaudeProcessConfig.extraArgs` at spawn. Single
    /// source of the dangerous-mode flag (#19).
    public var claudeExtraArgs: [String] {
        (dangerouslySkipPermissions ? [PermissionBypass.flag] : []) + extraArguments
    }

    /// How `claude` is started: the three settings an import changes together (#130).
    struct Launch: Equatable {
        var claudePath: String?
        var arguments: [String]
        var skipsPermissions: Bool
    }

    /// Counts the calls to `commit(_:)`, for the views that read `claudePathOverride`.
    private var committedLaunches = 0

    var launch: Launch {
        Launch(
            claudePath: claudePathOverride,
            arguments: extraArguments,
            skipsPermissions: dangerouslySkipPermissions)
    }

    /// Saves first and changes the settings only when that worked.
    func commit(_ launch: Launch) throws {
        let arguments = PermissionBypass.separate(from: launch.arguments).arguments
        let proposed = Launch(
            claudePath: launch.claudePath,
            arguments: arguments,
            skipsPermissions: launch.skipsPermissions)
        try persistence.save(persisted(with: proposed), to: Self.filename)
        adopt(proposed)
        Log.settings.notice("launch settings committed — path=\(proposed.claudePath != nil, privacy: .public) args=\(proposed.arguments.count, privacy: .public) dangerous=\(proposed.skipsPermissions, privacy: .public)")
    }

    /// Puts settings back after a failed import. They take effect even when saving fails again.
    func restore(_ launch: Launch) {
        adopt(launch)
        save()
    }

    private func adopt(_ launch: Launch) {
        _claudePathOverride = launch.claudePath
        _extraArguments = launch.arguments
        _dangerouslySkipPermissions = launch.skipsPermissions
        committedLaunches += 1
    }

    public init(persistence: SettingsPersistence = SettingsPersistence()) {
        self.persistence = persistence
        if let dto: PersistedDTO = try? persistence.load(from: Self.filename) {
            _claudePathOverride = dto.claudePathOverride
            _logLevel = dto.logLevel
            _dangerouslySkipPermissions = dto.dangerouslySkipPermissions ?? false
            _gatewayEnabled = dto.gatewayEnabled ?? true
            _gatewayCommand = dto.gatewayCommand
            _extraArguments = PermissionBypass.separate(from: dto.extraArguments ?? []).arguments
        }
    }

    private func save() {
        try? persistence.save(persisted(with: launch), to: Self.filename)
    }

    private func persisted(with launch: Launch) -> PersistedDTO {
        PersistedDTO(
            claudePathOverride: launch.claudePath,
            logLevel: _logLevel,
            dangerouslySkipPermissions: launch.skipsPermissions,
            gatewayEnabled: _gatewayEnabled,
            gatewayCommand: _gatewayCommand,
            extraArguments: launch.arguments
        )
    }

    private struct PersistedDTO: Codable {
        let claudePathOverride: String?
        let logLevel: LogLevel
        // Optional so a legacy advanced.json (predating this field) still decodes —
        // a non-optional Bool would fail the decode and reset ALL settings (#19).
        let dangerouslySkipPermissions: Bool?
        // Same rule, same reason (spec 2026-07-31).
        let gatewayEnabled: Bool?
        let gatewayCommand: [String]?
        let extraArguments: [String]?
    }
}
