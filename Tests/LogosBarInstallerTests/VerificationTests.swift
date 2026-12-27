import Foundation
import Testing
@testable import LogosBarInstaller

final class InstallFixture: Sendable {
    let root: URL
    var payload: URL { root.appending(path: "安裝 Logos Switch.app/Contents/Helpers/Logos Switch.app") }
    var installer: URL { root.appending(path: "安裝 Logos Switch.app") }
    var personal: URL { root.appending(path: "Personal/Applications") }
    var shared: URL { root.appending(path: "Shared/Applications") }
    var userApp: URL { personal.appending(path: "Logos Switch.app") }
    var sharedApp: URL { shared.appending(path: "Logos Switch.app") }

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "Install-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: personal.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        try makeApp(installer, id: "app.getlogos.logos.switch.installer", executable: "LogosBarInstaller")
        try makeApp(payload)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func makeApp(
        _ url: URL, version: String = "0.1.1", build: String = "2",
        id: String = "app.getlogos.logos.switch", executable: String = "LogosBar"
    ) throws {
        let contents = url.appending(path: "Contents")
        let binary = contents.appending(path: "MacOS/\(executable)")
        try FileManager.default.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("fixture \(version)".utf8).write(to: binary)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        let plist = ["CFBundleIdentifier": id, "CFBundleExecutable": executable,
                     "CFBundleVersion": build, "CFBundleShortVersionString": version, "CFBundlePackageType": "APPL"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: contents.appending(path: "Info.plist"))
    }
}

@Suite struct VerificationTests {
    // spectra-scenario: switcher-installer / Verify a signed pair
    @Test func verifyOnlyHasNoInstallationSideEffects() throws {
        let fixture = try InstallFixture()
        let version = try AppVerifier { url, role in
            (role == .installer && url.lastPathComponent == "安裝 Logos Switch.app") ||
            (role == .switcher && url.lastPathComponent == "Logos Switch.app")
        }.verifyPair(at: fixture.installer)
        #expect(version == (try AppVersion("0.1.1", "2")))
        #expect(!FileManager.default.fileExists(atPath: fixture.personal.path))
    }

    // spectra-scenario: switcher-installer / Reject an untrusted copy
    @Test func invalidSignatureInEitherLayerStopsVerification() throws {
        let fixture = try InstallFixture()
        #expect(throws: InstallError.invalidInstaller) {
            try AppVerifier.live.verifyPair(at: fixture.installer)
        }
        #expect(throws: InstallError.invalidApp) {
            try AppVerifier { _, role in role == .installer }.verifyPair(at: fixture.installer)
        }
    }

    @Test(arguments: [
        ("app.getlogos.logos", "LogosBar", "0.1.1", "2"),
        ("app.getlogos.logos.switch", "Logos", "0.1.1", "2"),
        ("app.getlogos.logos.switch", "LogosBar", "0.2.0", "2"),
        ("app.getlogos.logos.switch", "LogosBar", "0.1.1", "3")
    ])
    func metadataMustMatch(_ id: String, _ binary: String, _ version: String, _ build: String) throws {
        let fixture = try InstallFixture()
        try fixture.makeApp(fixture.payload, version: version, build: build, id: id, executable: binary)
        #expect(throws: InstallError.invalidApp) {
            try AppVerifier { _, _ in true }.verifyPair(at: fixture.installer)
        }
    }

    @Test(arguments: ["Contents", "Contents/Info.plist", "Contents/MacOS", "Contents/MacOS/LogosBar"])
    func rejectsSymlinksInBundle(_ path: String) throws {
        let fixture = try InstallFixture()
        let item = fixture.payload.appending(path: path)
        let other = fixture.root.appending(path: "other")
        try FileManager.default.moveItem(at: item, to: other)
        try FileManager.default.createSymbolicLink(at: item, withDestinationURL: other)
        #expect(throws: InstallError.invalidApp) {
            try AppVerifier { _, _ in true }.verifyPair(at: fixture.installer)
        }
    }

    @Test(arguments: [("0.1", "2"), ("0.1.beta","1"), ("+1.2.3", "4"), ("1.0.1","0"), ("0.1.1","-1"), ("", "")])
    func rejectsInvalidVersions(_ version: String, _ build: String) {
        #expect(throws: InstallError.invalidApp) { try AppVersion(version, build) }
    }
}
