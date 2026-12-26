import AppKit

enum TerminalFont {

    /// The font for a family or face name. The weight picks another face of the same family,
    /// except at 400, where the named face is used as it is.
    static func resolve(name: String, size: CGFloat, weight: Double) -> NSFont {
        let manager = NSFontManager.shared
        let named = NSFont(name: name, size: size)
            ?? manager.font(withFamily: name, traits: [], weight: appKitWeight(400), size: size)
        if weight != 400,
           let family = named?.familyName,
           let face = manager.font(
               withFamily: family, traits: [], weight: appKitWeight(weight), size: size) {
            return face
        }
        return named ?? .monospacedSystemFont(ofSize: size, weight: systemWeight(weight))
    }

    static func isInstalled(_ name: String) -> Bool {
        NSFont(name: name, size: 12) != nil
            || NSFontManager.shared.availableMembers(ofFontFamily: name) != nil
    }

    /// `NSFontManager` weights run from 0 to 15, with 5 for regular and 9 for bold.
    private static func appKitWeight(_ weight: Double) -> Int {
        switch weight {
        case ..<150: 2
        case ..<350: 3
        case ..<450: 5
        case ..<550: 6
        case ..<650: 8
        case ..<750: 9
        case ..<850: 10
        default: 11
        }
    }

    private static func systemWeight(_ weight: Double) -> NSFont.Weight {
        switch weight {
        case ..<150: .ultraLight
        case ..<250: .thin
        case ..<350: .light
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        case ..<750: .bold
        case ..<850: .heavy
        default: .black
        }
    }
}
