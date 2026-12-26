import Foundation

/// The one name of a file or folder that can be reached under several: links are followed, and
/// on a volume that ignores case the letters are the stored ones.
public enum RealPath {

    /// For a file that does not exist yet, the name is the one it would get in its folder.
    public static func of(_ path: String) -> String {
        if let found = realpath(path, nil) {
            defer { free(found) }
            return String(cString: found)
        }
        let folder = (path as NSString).deletingLastPathComponent
        guard !folder.isEmpty, folder != path else { return path }
        return (of(folder) as NSString).appendingPathComponent((path as NSString).lastPathComponent)
    }
}
