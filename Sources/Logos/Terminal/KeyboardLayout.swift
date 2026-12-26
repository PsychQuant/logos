import Carbon.HIToolbox

enum KeyboardLayout {

    /// The identifier of the selected input source, such as `com.apple.keylayout.US`. For an
    /// input method it is that of the method and not of the layout behind it, as in Orca.
    @MainActor
    static func currentID() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
        else { return nil }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }
}
