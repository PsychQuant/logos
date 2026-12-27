import Foundation
import Testing
@testable import LogosBarInstaller

extension InstallFixture {
    func plan(check: @escaping @Sendable (URL, AppVerifier.Role) -> Bool = { _,_ in true }) throws -> InstallPlan {
        try InstallPlan.resolve(installer: installer, personal: personal, shared: shared, verifier: AppVerifier(check: check))
    }
}

@Suite struct InstallationTests {
    // spectra-scenario: switcher-installer / Resolve both installation locations
    @Test func firstInstallDefaultsToPersonalAndLeavesOriginalLogosAlone() throws {
        let f = try InstallFixture()
        let original = f.shared.appending(path: "Logos.app")
        try f.makeApp(original, id: "app.getlogos.logos", executable: "Logos")
        let plan = try f.plan()
        #expect(plan.destination.path == f.userApp.path)
        #expect(plan.action == .install)
        #expect(!FileManager.default.fileExists(atPath: f.personal.path))
        #expect(FileManager.default.fileExists(atPath: original.path))
    }

    @Test(arguments: [false, true])
    func updateUsesExistingLocation(shared: Bool) throws {
        let f = try InstallFixture()
        let location = shared ? f.sharedApp : f.userApp
        try f.makeApp(location, version: "0.1.0", build: "1")
        let plan = try f.plan()
        #expect(plan.destination.path == location.path)
        #expect(plan.action == .update)
    }

    @Test func duplicateStopsWithoutGuessing() throws {
        let f = try InstallFixture()
        try f.makeApp(f.userApp)
        try f.makeApp(f.sharedApp)
        #expect(throws: InstallError.duplicate) { try f.plan() }
    }

    // spectra-scenario: switcher-installer / Refuse a downgrade or reopen the current build
    @Test func exactBuildOnlyReopens() throws {
        let f = try InstallFixture()
        try f.makeApp(f.sharedApp)
        let plan = try f.plan()
        #expect(plan.action == .reopen)
    }

    @Test(arguments: [("0.1.2","3"), ("0.1.10","1"), ("0.1.0","3"), ("0.1.0","2")])
    func preventsDowngradeAndReusedBuildNumbers(_ version: String, _ build: String) throws {
        let f = try InstallFixture()
        try f.makeApp(f.userApp, version: version, build: build)
        let original = try DirectoryID.read(f.userApp)
        #expect(throws: InstallError.versionConflict) { try f.plan() }
        #expect(try DirectoryID.read(f.userApp) == original)
    }

    @Test func existingCopyNeedsItsOwnVerifiedSignature() throws {
        let f = try InstallFixture()
        try f.makeApp(f.sharedApp)
        let target = f.sharedApp.path
        #expect(throws: InstallError.invalidApp) { try f.plan { url, _ in url.path != target } }
        try f.makeApp(f.sharedApp, id: "app.getlogos.logos")
        #expect(throws: InstallError.invalidApp) { try f.plan() }
    }

    @Test func leavesSameNamedFileUntouched() throws {
        let f = try InstallFixture()
        let contents = Data("keep me".utf8)
        try contents.write(to: f.sharedApp)
        #expect(throws: InstallError.invalidApp) { try f.plan() }
        #expect(try Data(contentsOf: f.sharedApp) == contents)
    }

    @Test(arguments: [true, false])
    func refusesLinkedLocation(linkFolder: Bool) throws {
        let f = try InstallFixture()
        let link = linkFolder ? f.personal : f.sharedApp
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: f.payload)
        #expect(throws: InstallError.invalidApp) { try f.plan() }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == f.payload.path)
    }
}

private extension InstallFixture {
    func setup(
        check: @escaping @Sendable (URL, AppVerifier.Role) -> Bool = { _,_ in true },
        stop: @escaping @MainActor @Sendable (URL) async throws -> Bool = { _ in false },
        launch: @escaping @MainActor @Sendable (URL) async throws -> Void = { _ in }
    ) -> Installation {
        Installation(installer: installer, personal: personal, shared: shared,
                     verifier: AppVerifier(check: check), stop: stop, launch: launch)
    }

    func version(_ url: URL) throws -> String {
        try AppVerifier { _,_ in true }.appVersion(at: url).name
    }

    func leftovers(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix(".logos-switch-") }
    }
}

@MainActor
extension InstallationTests {
    @Test func realFilesFirstInstallAndRepeat() async throws {
        let f = try InstallFixture()
        var launches: [URL] = []
        let run = f.setup(launch: { url in launches.append(url) })
        #expect(try await run.run() == .install)
        let installed = try #require(try DirectoryID.read(f.userApp))
        #expect(try f.version(f.userApp) == "0.1.1")
        #expect(try await run.run() == .reopen)
        #expect(try DirectoryID.read(f.userApp) == installed)
        #expect(launches.map(\.path) == [f.userApp.path, f.userApp.path])
        #expect(try f.leftovers(in: f.personal).isEmpty)
    }

    @Test(arguments: [false, true])
    func swapKeepsBackupUntilLaunchSucceeds(shared: Bool) async throws {
        let f = try InstallFixture()
        let target = shared ? f.sharedApp : f.userApp
        let parent = target.deletingLastPathComponent()
        try f.makeApp(target, version: "0.1.0", build: "1")
        let old = try #require(try DirectoryID.read(target))
        let preference = parent.appending(path: "keep-settings")
        try Data("unchanged".utf8).write(to: preference)
        var calls: [String] = []
        let run = f.setup(stop: { url async throws -> Bool in
            #expect(try DirectoryID.read(url) == old)
            #expect(try f.leftovers(in: parent).count == 1)
            calls.append("stop")
            return true
        }, launch: { url in
            let folder = try #require(try f.leftovers(in: parent).first)
            #expect(try DirectoryID.read(parent.appending(path: folder + "/Logos Switch.app")) == old)
            #expect(try f.version(url) == "0.1.1")
            calls.append("start")
        })
        #expect(try await run.run() == .update)
        #expect(calls == ["stop", "start"])
        #expect(try f.leftovers(in: parent).isEmpty)
        #expect(try Data(contentsOf: preference) == Data("unchanged".utf8))
    }

    @Test func brokenStagedCopyStopsBeforeQuit() async throws {
        let f = try InstallFixture()
        try f.makeApp(f.sharedApp, version: "0.1.0", build: "1")
        let run = f.setup(check: { url, _ in !url.path.contains("/.logos-switch-") },
                          stop: { _ in Issue.record("Stopped a valid app before validating its replacement"); return false })
        await #expect(throws: InstallError.invalidApp) { try await run.run() }
        #expect(try f.version(f.sharedApp) == "0.1.0")
        #expect(try f.leftovers(in: f.shared).isEmpty)
    }

    // spectra-scenario: switcher-installer / An app cannot stop
    @Test(arguments: [InstallError.busy, .differentLocation])
    func refusesToReplaceLiveCopy(_ reason: InstallError) async throws {
        let f = try InstallFixture()
        try f.makeApp(f.sharedApp, version: "0.1.0", build: "1")
        let old = try DirectoryID.read(f.sharedApp)
        let run = f.setup(stop: { _ in throw reason })
        await #expect(throws: reason) { try await run.run() }
        #expect(try DirectoryID.read(f.sharedApp) == old)
        #expect(try f.leftovers(in: f.shared).isEmpty)
    }

    @Test func newOccupantDuringQuitIsNotOverwritten() async throws {
        let f = try InstallFixture()
        try f.makeApp(f.sharedApp, version: "0.1.0", build: "1")
        let saved = f.root.appending(path: "kept")
        let run = f.setup(stop: { target in
            try FileManager.default.moveItem(at: target, to: saved)
            try f.makeApp(target, version: "2.0.0", build: "200")
            return false
        })
        await #expect(throws: InstallError.changed) { try await run.run() }
        #expect(try f.version(f.sharedApp) == "2.0.0")
        #expect(try f.version(saved) == "0.1.0")
    }

    // spectra-scenario: switcher-installer / Recover a failed launch
    @Test(arguments: [false, true])
    func rollbackPreservesOriginalAndRestartsOnlyIfRunning(wasRunning: Bool) async throws {
        let f = try InstallFixture()
        try f.makeApp(f.userApp, version: "0.1.0", build: "1")
        let old = try DirectoryID.read(f.userApp)
        var launched: [String] = []
        let run = f.setup(stop: { _ in wasRunning }, launch: { url in
            let version = try f.version(url)
            launched.append(version)
            if version == "0.1.1" { throw InstallError.launch }
        })
        await #expect(throws: InstallError.launch) { try await run.run() }
        #expect(try DirectoryID.read(f.userApp) == old)
        #expect(launched == (wasRunning ? ["0.1.1","0.1.0"] : ["0.1.1"]))
        #expect(try f.leftovers(in: f.personal).isEmpty)
    }

    @Test func failedFirstLaunchRemovesOnlyTheNewCopy() async throws {
        let f = try InstallFixture()
        let run = f.setup(launch: { _ in throw InstallError.launch })
        await #expect(throws: InstallError.launch) { try await run.run() }
        #expect(try DirectoryID.read(f.userApp) == nil)
        #expect(try f.version(f.payload) == "0.1.1")
        #expect(try f.leftovers(in: f.personal).isEmpty)
    }

    @Test func unsafeRollbackKeepsOriginalAndReportsItsLocation() async throws {
        let f = try InstallFixture()
        try f.makeApp(f.sharedApp, version: "0.1.0", build: "1")
        let original = try DirectoryID.read(f.sharedApp)
        let run = f.setup(launch: { url in
            try FileManager.default.moveItem(at: url, to: f.root.appending(path: "moved"))
            try f.makeApp(url, version: "2.0.0", build: "200")
            throw InstallError.launch
        })
        do {
            _ = try await run.run()
            Issue.record("Expected a recovery path")
        } catch InstallError.recovery(let folder) {
            #expect(try DirectoryID.read(folder.appending(path: "Logos Switch.app")) == original)
            #expect(try f.version(f.sharedApp) == "2.0.0")
        }
    }
}

@MainActor
extension InstallationTests {
    @Test func readOnlyDestinationFailsBeforeStop() async throws {
        let f = try InstallFixture()
        try f.makeApp(f.sharedApp, version: "0.1.0", build: "1")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: f.shared.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f.shared.path) }
        let run = f.setup(stop: { _ in Issue.record("Cannot stop without a staged copy"); return false })
        await #expect(throws: (any Error).self) { try await run.run() }
        #expect(try f.version(f.sharedApp) == "0.1.0")
    }

    @Test func competingInstallationWhileWaitingNeverReplacesTheOldApp() async throws {
        let f = try InstallFixture()
        try f.makeApp(f.sharedApp, version: "0.1.0", build: "1")
        let run = f.setup(stop: { _ in
            try f.makeApp(f.userApp)
            return false
        })
        await #expect(throws: InstallError.duplicate) { try await run.run() }
        #expect(try f.version(f.sharedApp) == "0.1.0")
        #expect(try f.version(f.userApp) == "0.1.1")
    }

    @Test func reportsWhenOriginalWasRestoredButDidNotRestart() async throws {
        let f = try InstallFixture()
        try f.makeApp(f.userApp, version: "0.1.0", build: "1")
        let run = f.setup(stop: { _ in true }, launch: { _ in throw InstallError.launch })
        await #expect(throws: InstallError.restoredNotRunning) { try await run.run() }
        #expect(try f.version(f.userApp) == "0.1.0")
    }
}
