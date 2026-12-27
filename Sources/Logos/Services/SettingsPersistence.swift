import Foundation
import LogoSwitch

public struct SettingsPersistence {

    public static let defaultDirectory: String = {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!.path
        return "\(appSupport)/Logos"
    }()

    public let directory: String

    public init(directory: String = SettingsPersistence.defaultDirectory) {
        self.directory = directory
    }

    /// - Parameter isReplacing: Write a new file and put it in the place of the present one,
    ///   so that a failure halfway leaves the present one whole. A link stays, and the file
    ///   it leads to is replaced.
    public func save<T: Encodable>(
        _ value: T, to filename: String, isReplacing: Bool = false
    ) throws {
        try FileManager.default.createDirectory(
            atPath: directory,
            withIntermediateDirectories: true
        )
        let data = try Self.encode(value)
        let path = "\(directory)/\(filename)"
        guard isReplacing, FileManager.default.fileExists(atPath: path) else {
            return try data.write(to: URL(fileURLWithPath: path))
        }
        try data.write(to: URL(fileURLWithPath: RealPath.of(path)), options: .atomic)
    }

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(value)
    }

    public func load<T: Decodable>(from filename: String) throws -> T? {
        let path = "\(directory)/\(filename)"
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        return try JSONDecoder().decode(T.self, from: data)
    }
}
