import Carbon.HIToolbox

/// System-wide shortcuts, registered through Carbon, which needs no Accessibility permission.
final class HotKeyRegistry {
    private var registered: [UInt32: (ref: EventHotKeyRef, actionID: String)] = [:]
    private var handler: EventHandlerRef?
    private var nextID: UInt32 = 1
    private let onPress: (String) -> Void

    private static let signature: OSType = 0x5357_4244 // 'SWBD'

    init(onPress: @escaping (String) -> Void) {
        self.onPress = onPress
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr else { return status }
            let registry = Unmanaged<HotKeyRegistry>.fromOpaque(context).takeUnretainedValue()
            return MainActor.assumeIsolated { registry.press(id) } ? noErr : OSStatus(eventNotHandledErr)
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    private func press(_ id: EventHotKeyID) -> Bool {
        guard id.signature == Self.signature, let actionID = registered[id.id]?.actionID else { return false }
        onPress(actionID)
        return true
    }

    /// Replaces every registration. Returns the actions whose keys another app already holds.
    func register(_ combos: [String: KeyCombo]) -> Set<String> {
        for (ref, _) in registered.values { UnregisterEventHotKey(ref) }
        registered = [:]
        var refused: Set<String> = []
        for (actionID, combo) in combos {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(combo.keyCode), combo.carbonModifiers,
                                             EventHotKeyID(signature: Self.signature, id: nextID),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                registered[nextID] = (ref, actionID)
            } else {
                refused.insert(actionID)
            }
            nextID += 1
        }
        return refused
    }
}
