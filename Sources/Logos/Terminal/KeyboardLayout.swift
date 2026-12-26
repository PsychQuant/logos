import Carbon.HIToolbox

enum KeyboardLayout {

    /// The identifier of the Latin layout in use, such as `com.apple.keylayout.US`. With an
    /// input method selected, this is the layout that typed Latin letters last.
    @MainActor
    static func currentID() -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
        else { return nil }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }
}
