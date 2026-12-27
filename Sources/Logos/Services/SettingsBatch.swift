import Foundation

/// Several settings files that are replaced together (#130). Everything that can fail easily,
/// such as writing to a full disk, happens before the first file is replaced; after that
/// there is only renaming left.
struct SettingsBatch {

    enum Failure: Error, Equatable {
        /// No file was changed.
        case nothingChanged
        /// This file is a symbolic link, and no file was changed. Where a link leads can be
        /// shared with another settings file or belong to Orca.
        case link(String)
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
            place = folder.appending(path: name)
            new = folder.appending(path: ".\(UUID().uuidString)-new-\(name)")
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
            } else {
                try Self.createPrivateFile(new)
            }
            try data.write(to: new)
        }

        /// An empty file that only the user can read. A folder can hand down an access list,
        /// which counts beside the permissions, so that is removed.
        private static func createPrivateFile(_ url: URL) throws {
            let file = open(url.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
            guard file >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
            defer { close(file) }
            let list = acl_init(0)
            defer { acl_free(UnsafeMutableRawPointer(list)) }
            guard let list, acl_set_fd(file, list) == 0 else {
                throw POSIXError(.init(rawValue: errno) ?? .EIO)
            }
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

    func write(replace: Replace = Self.rename) throws(Failure) {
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
            guard (try? FileManager.default.destinationOfSymbolicLink(atPath: file.place.path)) == nil
            else { throw .link(name) }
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
