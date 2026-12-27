import Darwin
import Foundation

enum InstallError: Error, Equatable {
    case invalidInstaller, invalidApp, duplicate, versionConflict
    case differentLocation, busy, cannotWrite, changed, launch, restoredNotRunning
    case recovery(URL)
}

struct AppVersion: Equatable, Sendable {
    let components: [UInt32]
    let build: UInt32
    var name: String { components.map(String.init).joined(separator: ".") }

    init(_ version: String, _ revision: String) throws {
        let fields = version.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = fields.compactMap { UInt32($0) }
        guard fields.count == 3, numbers.count == 3,
              numbers.map(String.init).joined(separator: ".") == version,
              let build = UInt32(revision), build > 0, String(build) == revision else {
            throw InstallError.invalidApp
        }
        self.components = numbers
        self.build = build
    }
}

/// Read the directory itself, never the destination of a symbolic link.
struct DirectoryID: Equatable, Sendable {
    let device: dev_t
    let inode: ino_t

    static func read(_ url: URL) throws -> Self? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        guard info.st_mode & S_IFMT == S_IFDIR else { throw InstallError.invalidApp }
        return Self(device: info.st_dev, inode: info.st_ino)
    }
}

struct AppVerifier: Sendable {
    enum Role: Sendable {
        case installer, switcher
        var identifier: String {
            self == .installer ? "app.getlogos.logos.switch.installer" : "app.getlogos.logos.switch"
        }
        var executable: String { self == .installer ? "LogosBarInstaller" : "LogosBar" }
    }

    static let appName = "Logos Switch.app"
    static func payload(in root: URL) -> URL {
        root.appending(path: "Contents/Helpers/\(appName)", directoryHint: .isDirectory)
    }

    let check: @Sendable (URL, Role) -> Bool

    // Both roles require the project's Developer ID Application team. Validate with
    // the system tool to keep this target independent of the credential reader.
    static let live = AppVerifier { url, role in
        let requirement = """
        identifier "\(role.identifier)" and anchor apple generic
        and certificate 1[field.1.2.840.113635.100.6.2.6] exists
        and certificate leaf[field.1.2.840.113635.100.6.1.13] exists
        and certificate leaf[subject.OU] = "6W377FS7BS"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--verify", "--all-architectures", "--strict", "--deep", "-R=\(requirement)", url.path]
        process.environment = ["PATH": "/usr/bin:/bin"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationReason == .exit && process.terminationStatus == 0
    }

    func verifyPair(at installer: URL) throws -> AppVersion {
        guard let version = try? version(at: installer, role: .installer),
              try DirectoryID.read(installer.appending(path: "Contents/Helpers")) != nil else {
            throw InstallError.invalidInstaller
        }
        guard try appVersion(at: Self.payload(in: installer)) == version else { throw InstallError.invalidApp }
        return version
    }

    func appVersion(at url: URL) throws -> AppVersion {
        try version(at: url, role: .switcher)
    }

    private func version(at root: URL, role: Role) throws -> AppVersion {
        let contents = root.appending(path: "Contents")
        let macOS = contents.appending(path: "MacOS")
        let binary = macOS.appending(path: role.executable)
        let info = contents.appending(path: "Info.plist")
        guard try DirectoryID.read(root) != nil,
              try DirectoryID.read(contents) != nil, try DirectoryID.read(macOS) != nil,
              Self.regularFile(info), Self.regularFile(binary),
              FileManager.default.isExecutableFile(atPath: binary.path),
              check(root, role),
              let bytes = try? Data(contentsOf: info),
              let fields = try? PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any],
              fields["CFBundleIdentifier"] as? String == role.identifier,
              fields["CFBundlePackageType"] as? String == "APPL",
              fields["CFBundleExecutable"] as? String == role.executable,
              let name = fields["CFBundleShortVersionString"] as? String,
              let build = fields["CFBundleVersion"] as? String else {
            throw InstallError.invalidApp
        }
        return try AppVersion(name, build)
    }

    private static func regularFile(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG
    }
}
