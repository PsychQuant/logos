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
        /// These files were replaced and could not be put back. What they held before is in
        /// the backups, in the same folder.
        case leftBehind([String], backups: [String])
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
            // Unlike `fileExists`, this also finds a link that leads nowhere.
            if (try? manager.attributesOfItem(atPath: place.path)) != nil {
                let copy = place.deletingLastPathComponent()
                    .appending(path: "\(name).before-import-\(UUID().uuidString)")
                old = copy
                try manager.copyItem(at: place, to: copy)
                // Written into a second copy, so that permissions and access list stay.
                try manager.copyItem(at: place, to: new)
                // The copy of a link is a link. Looking at the copy leaves no time in which
                // the file could still be exchanged for one.
                guard (try? manager.destinationOfSymbolicLink(atPath: new.path)) == nil else {
                    throw Failure.link(name)
                }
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
        var backups: [URL] = []
        defer {
            for file in files {
                for copy in [file.new, file.old].compactMap(\.self) where !backups.contains(copy) {
                    try? FileManager.default.removeItem(at: copy)
                }
            }
        }
        for (name, data) in contents {
            var file = File(name: name, in: folder)
            let result = Result { try file.prepare(data) }
            files.append(file)
            if case .failure(let error) = result { throw error as? Failure ?? .nothingChanged }
        }
        for (index, file) in files.enumerated() {
            do {
                try replace(file.new, file.place)
            } catch {
                let left = files[..<index].filter { !putBack($0, replace) }
                guard !left.isEmpty else { throw .nothingChanged }
                backups = left.compactMap(\.old)
                throw .leftBehind(left.map(\.name), backups: backups.map(\.lastPathComponent))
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
