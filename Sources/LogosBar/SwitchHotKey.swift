import Carbon.HIToolbox

/// Registers just one shortcut. No event tap or Input Monitoring permission.
@MainActor
final class SwitchHotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: @MainActor () -> Void
    private static let identifier = EventHotKeyID(signature: 0x4C475342, id: 1) // LGSB

    init?(action: @escaping @MainActor () -> Void) {
        self.action = action
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let status = InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            let shortcut = Unmanaged<SwitchHotKey>.fromOpaque(context).takeUnretainedValue()
            var identifier = EventHotKeyID()
            let read = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard read == noErr, identifier.signature == SwitchHotKey.identifier.signature,
                  identifier.id == SwitchHotKey.identifier.id else { return OSStatus(eventNotHandledErr) }
            // Carbon delivers events on the application's main event loop.
            MainActor.assumeIsolated { shortcut.action() }
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { return nil }
        guard RegisterEventHotKey(
            UInt32(kVK_ANSI_L), UInt32(controlKey | optionKey | cmdKey),
            Self.identifier, target, OptionBits(kEventHotKeyExclusive), &hotKey
        ) == noErr else { return nil }
    }

    isolated deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
