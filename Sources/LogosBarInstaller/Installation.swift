import Darwin
import Foundation

struct InstallPlan: Sendable {
    enum Action { case install, update, reopen }

    let action: Action
    let destination: URL
    let original: DirectoryID?
    let installedVersion: AppVersion?
    let payloadVersion: AppVersion

    static func resolve(installer: URL, personal: URL, shared: URL, verifier: AppVerifier) throws -> Self {
        let version = try verifier.verifyPair(at: installer)
        let targets = try [personal, shared].compactMap { folder -> (URL, DirectoryID)? in
            guard try DirectoryID.read(folder) != nil else { return nil }
            let target = folder.appending(path: AppVerifier.appName, directoryHint: .isDirectory)
            guard let id = try DirectoryID.read(target) else { return nil }
            return (target, id)
        }
        guard targets.count < 2 else { throw InstallError.duplicate }
        guard let (target, original) = targets.first else {
            return Self(action: .install,
                        destination: personal.appending(path: AppVerifier.appName, directoryHint: .isDirectory),
                        original: nil, installedVersion: nil, payloadVersion: version)
        }

        let installed = try verifier.appVersion(at: target)
        if installed != version {
            guard installed.build < version.build,
                  !version.components.lexicographicallyPrecedes(installed.components) else {
                throw InstallError.versionConflict
            }
        }
        return Self(action: installed == version ? .reopen : .update, destination: target,
                    original: original, installedVersion: installed, payloadVersion: version)
    }
}

struct Installation: Sendable {
    let installer: URL
    let personal: URL
    let shared: URL
    let verifier: AppVerifier
    let stop: @MainActor @Sendable (URL) async throws -> Bool
    let launch: @MainActor @Sendable (URL) async throws -> Void

    func run() async throws -> InstallPlan.Action {
        let plan = try InstallPlan.resolve(installer: installer, personal: personal, shared: shared, verifier: verifier)
        let target = plan.destination
        if plan.action == .reopen {
            guard try DirectoryID.read(target) == plan.original else { throw InstallError.changed }
            try await launch(target)
            return .reopen
        }

        let parent = target.deletingLastPathComponent()
        let files = FileManager.default
        if try DirectoryID.read(parent) == nil {
            guard plan.action == .install else { throw InstallError.changed }
            try files.createDirectory(at: parent, withIntermediateDirectories: false)
        }
        guard let parentID = try DirectoryID.read(parent) else { throw InstallError.cannotWrite }
        let work = parent.appending(path: ".logos-switch-\(UUID().uuidString)", directoryHint: .isDirectory)
        let staged = work.appending(path: AppVerifier.appName, directoryHint: .isDirectory)
        try files.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        guard let workID = try DirectoryID.read(work) else { throw InstallError.cannotWrite }

        // Never remove a replaced staging directory, or an old app we could not safely restore.
        var preserve = false
        defer {
            if !preserve, (try? DirectoryID.read(parent)) == parentID, (try? DirectoryID.read(work)) == workID {
                try? files.removeItem(at: work)
            }
        }

        try files.copyItem(at: AppVerifier.payload(in: installer), to: staged)
        guard let prepared = try DirectoryID.read(staged),
              try verifier.appVersion(at: staged) == plan.payloadVersion else { throw InstallError.invalidApp }

        func matches(targetID: DirectoryID?, stagedID: DirectoryID?) throws -> Bool {
            guard try DirectoryID.read(parent) == parentID,
                  try DirectoryID.read(work) == workID,
                  try DirectoryID.read(target) == targetID,
                  try DirectoryID.read(staged) == stagedID else { return false }
            return true
        }

        let alternate = plan.action == .install || parent.path == personal.path ? shared : personal
        func readyToExchange() throws -> Bool {
            guard try matches(targetID: plan.original, stagedID: prepared) else { return false }
            if try DirectoryID.read(alternate) != nil,
               try DirectoryID.read(alternate.appending(path: AppVerifier.appName)) != nil {
                throw InstallError.duplicate
            }
            if let originalVersion = plan.installedVersion,
               try verifier.appVersion(at: target) != originalVersion { return false }
            return true
        }

        guard try readyToExchange() else { throw InstallError.changed }
        let wasRunning = try await stop(target)
        let mode = UInt32(plan.original == nil ? RENAME_EXCL : RENAME_SWAP)
        do {
            guard try readyToExchange(), try verifier.appVersion(at: staged) == plan.payloadVersion,
                  try matches(targetID: plan.original, stagedID: prepared) else { throw InstallError.changed }
            guard renamex_np(staged.path, target.path, mode) == 0 else { throw InstallError.cannotWrite }
        } catch {
            if wasRunning, let original = plan.original, (try? DirectoryID.read(target)) == original,
               (try? verifier.appVersion(at: target)) == plan.installedVersion {
                try? await launch(target)
            }
            throw error
        }

        preserve = true
        func swapped() -> Bool {
            (try? matches(targetID: prepared, stagedID: plan.original)) == true
        }
        guard swapped() else { throw InstallError.recovery(work) }
        do {
            guard try verifier.appVersion(at: target) == plan.payloadVersion else { throw InstallError.invalidApp }
            try await launch(target)
        } catch {
            // A failed launch can leave a process alive. Never swap a running or unrelated app.
            guard swapped(), (try? await stop(target)) != nil, swapped() else { throw InstallError.recovery(work) }
            if let expected = plan.installedVersion, (try? verifier.appVersion(at: staged)) != expected {
                throw InstallError.recovery(work)
            }
            guard swapped(), renamex_np(target.path, staged.path, mode) == 0,
                  (try? matches(targetID: plan.original, stagedID: prepared)) == true else {
                throw InstallError.recovery(work)
            }
            preserve = false
            if wasRunning && plan.original != nil {
                do { try await launch(target) } catch { throw InstallError.restoredNotRunning }
            }
            throw InstallError.launch
        }
        guard swapped() else { throw InstallError.recovery(work) }
        preserve = false
        return plan.action
    }
}
