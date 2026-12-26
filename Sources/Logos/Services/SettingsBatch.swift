import Foundation
import LogoSwitch

/// Several settings files that are replaced together (#130). Everything that can fail easily,
/// such as writing to a full disk, happens before the first file is replaced; after that
/// there is only renaming left.
struct SettingsBatch {

    enum Failure: Error, Equatable {
        /// No file was changed.
        case nothingChanged
        /// These files were replaced and could not be put back.
        case leftBehind([String])
    }

    /// Moves the first file to the place of the second.
    typealias Replace = (URL, URL) throws -> Void

    private struct File {
        let name: String
        let place: URL
        /// Beside the present file, because only there it can simply be renamed.
        let new: URL
        /// A copy of the present file, if there is one.
        private(set) var old: URL?

        init(name: String, in folder: URL) {
            self.name = name
            // Replacing a symbolic link would cut off the file the user keeps elsewhere.
            place = URL(fileURLWithPath: RealPath.of(folder.appending(path: name).path))
            new = place.deletingLastPathComponent().appending(path: ".\(UUID().uuidString)-new-\(name)")
        }

        mutating func prepare(_ data: Data) throws {
            let manager = FileManager.default
            try manager.createDirectory(
                at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
            if manager.fileExists(atPath: place.path) {
                let copy = place.deletingLastPathComponent()
                    .appending(path: ".\(UUID().uuidString)-old-\(name)")
                old = copy
                try manager.copyItem(at: place, to: copy)
                // Written into a second copy, so that permissions and access list stay.
                try manager.copyItem(at: place, to: new)
            }
            try data.write(to: new)
        }
    }

    private let folder: URL
    private var contents: [(name: String, data: Data)] = []

    init(directory: String) {
        folder = URL(fileURLWithPath: directory)
    }

    mutating func add<T: Encodable>(_ value: T, as name: String) throws {
        contents.append((name, try SettingsPersistence.encode(value)))
    }

    /// - Parameter isForeign: Whether a file belongs to somebody else and must be left alone.
    ///   A link in the folder can lead there.
    func write(
        isForeign: (URL) -> Bool = { _ in false }, replace: Replace = Self.rename
    ) throws(Failure) {
        var files: [File] = []
        defer {
            for file in files {
                for copy in [file.new, file.old].compactMap(\.self) {
                    try? FileManager.default.removeItem(at: copy)
                }
            }
        }
        for (name, data) in contents {
            var file = File(name: name, in: folder)
            guard !isForeign(file.place), !files.contains(where: { $0.place == file.place }) else {
                throw .nothingChanged
            }
            let isPrepared = (try? file.prepare(data)) != nil
            files.append(file)
            guard isPrepared else { throw .nothingChanged }
        }
        for (index, file) in files.enumerated() {
            do {
                try replace(file.new, file.place)
            } catch {
                let left = files[..<index].filter { !putBack($0, replace) }
                throw left.isEmpty ? .nothingChanged : .leftBehind(left.map(\.name))
            }
        }
    }

    private func putBack(_ file: File, _ replace: Replace) -> Bool {
        do {
            if let old = file.old {
                try replace(old, file.place)
            } else {
                try FileManager.default.removeItem(at: file.place)
            }
            return true
        } catch {
            return false
        }
    }

    static func rename(_ source: URL, _ destination: URL) throws {
        guard Darwin.rename(source.path, destination.path) == 0 else {
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
    }
}
