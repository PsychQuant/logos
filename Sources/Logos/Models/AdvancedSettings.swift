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
    /// Setting this notifies no view: the settings field sets it at every keystroke. `adopt(_:)`
    /// does notify. Sessions that run keep the program they started with (#152).
    public var claudePathOverride: String? {
        get {
            _ = adoptedLaunches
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

    /// What a terminal starts with these settings.
    /// - Parameter arguments: The saved ones if there are no others; see `SessionLaunch`.
    func processConfig(
        executablePath: String, account: Account?, arguments: [String]? = nil,
        workingDirectory: String?,
        baseEnvironment: [String: String], gatewayBaseURL: URL?
    ) -> ClaudeProcessConfig {
        ClaudeProcessConfig(
            executablePath: executablePath, account: account,
            extraArgs: arguments ?? claudeExtraArgs,
            workingDirectory: workingDirectory, baseEnvironment: baseEnvironment,
            gatewayBaseURL: gatewayBaseURL)
    }

    /// How `claude` is started: the three settings an import changes together (#130).
    struct Launch: Equatable {
        var claudePath: String?
        var arguments: [String]
        var skipsPermissions: Bool
    }

    /// Counts the calls to `adopt(_:)`, for the views that read `claudePathOverride`.
    private var adoptedLaunches = 0

    var launch: Launch {
        Launch(
            claudePath: claudePathOverride,
            arguments: extraArguments,
            skipsPermissions: dangerouslySkipPermissions)
    }

    /// See `TerminalConfig.add(_:to:)`.
    func add(_ launch: Launch, to batch: inout SettingsBatch) throws {
        try batch.add(persisted(with: launch), as: Self.filename)
    }

    func adopt(_ launch: Launch) {
        _claudePathOverride = launch.claudePath
        _extraArguments = PermissionBypass.separate(from: launch.arguments).arguments
        _dangerouslySkipPermissions = launch.skipsPermissions
        adoptedLaunches += 1
        Log.settings.notice("launch settings imported — path=\(launch.claudePath != nil, privacy: .public) args=\(launch.arguments.count, privacy: .public) dangerous=\(launch.skipsPermissions, privacy: .public)")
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
            extraArguments: PermissionBypass.separate(from: launch.arguments).arguments
        )
    }

    fileprivate struct PersistedDTO: Codable {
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

private extension AdvancedSettings.PersistedDTO {
    /// A file from before the extra arguments can hold anything under their name, which must
    /// not reset the other settings.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        claudePathOverride = try container.decodeIfPresent(String.self, forKey: .claudePathOverride)
        logLevel = try container.decode(AdvancedSettings.LogLevel.self, forKey: .logLevel)
        dangerouslySkipPermissions = try container.decodeIfPresent(
            Bool.self, forKey: .dangerouslySkipPermissions)
        gatewayEnabled = try container.decodeIfPresent(Bool.self, forKey: .gatewayEnabled)
        gatewayCommand = try container.decodeIfPresent([String].self, forKey: .gatewayCommand)
        extraArguments = try? container.decodeIfPresent([String].self, forKey: .extraArguments)
    }
}
