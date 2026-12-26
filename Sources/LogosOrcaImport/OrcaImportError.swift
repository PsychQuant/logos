import Foundation

/// Why Orca's settings could not be read. Nothing here carries text from Orca's files,
/// because that text could be a secret.
public enum OrcaImportError: Error, Equatable, LocalizedError {
    case notFound
    case unreadableIndex
    case notADatabase
    case unsupportedVersion(Int)
    case unexpectedStructure
    case changedWhileReading
    case unreadableSettingsFile
    /// SQLite's result code.
    case cannotRead(Int32)

    public var errorDescription: String? {
        switch self {
        case .notFound:
            "No Orca settings were found on this Mac."
        case .unreadableIndex:
            "Orca's list of profiles could not be read."
        case .notADatabase:
            "Orca's settings are not in a database Logos can read."
        case .unsupportedVersion(let version):
            "This version of Orca stores its settings in format \(version), which Logos does not know yet."
        case .unexpectedStructure:
            "Orca's settings are not laid out the way Logos expects."
        case .changedWhileReading:
            "Orca was saving its settings at the same moment. Try again."
        case .unreadableSettingsFile:
            "Orca's settings.json has a mistake in it and could not be read."
        case .cannotRead(let code):
            "Orca's settings could not be read (SQLite error \(code))."
        }
    }
}
