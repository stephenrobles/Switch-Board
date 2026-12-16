import AppKit
import Carbon.HIToolbox

/// A key plus modifiers. Keys are remembered by position (key code), so the number row and the
/// numeric keypad can do different things, and shortcuts stay put when the keyboard layout changes.
nonisolated struct KeyCombo: Codable, Hashable, Sendable {
    var keyCode: UInt16
    /// Raw `NSEvent.ModifierFlags`, limited to the four that matter.
    var modifiers: UInt

    static let relevantModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    init(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags = []) {
        self.keyCode = UInt16(keyCode)
        self.modifiers = modifiers.intersection(Self.relevantModifiers).rawValue
    }

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var isFunctionKey: Bool { Self.functionKeys[Int(keyCode)] != nil }

    /// A bare letter taken over system-wide would make it impossible to type that letter anywhere.
    var canWorkEverywhere: Bool { isFunctionKey || !flags.intersection([.command, .option, .control]).isEmpty }

    var carbonModifiers: UInt32 {
        var result = 0
        if flags.contains(.command) { result |= cmdKey }
        if flags.contains(.option) { result |= optionKey }
        if flags.contains(.control) { result |= controlKey }
        if flags.contains(.shift) { result |= shiftKey }
        return UInt32(result)
    }
}

extension KeyCombo {
    init(event: NSEvent) {
        self.init(Int(event.keyCode), event.modifierFlags)
    }

    /// "⌃⌥⇧⌘1", in the order macOS menus use.
    var display: String {
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.shift) { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        return text + keyName
    }

    private var keyName: String {
        let code = Int(keyCode)
        if let number = Self.functionKeys[code] { return "F\(number)" }
        if let name = Self.namedKeys[code] { return name }
        let character = Self.character(for: keyCode)
        let name = character.isEmpty ? "Key \(code)" : character.uppercased()
        return Self.keypadKeys.contains(code) ? "Keypad \(name)" : name
    }

    private nonisolated static let functionKeys: [Int: Int] = [
        kVK_F1: 1, kVK_F2: 2, kVK_F3: 3, kVK_F4: 4, kVK_F5: 5, kVK_F6: 6, kVK_F7: 7, kVK_F8: 8, kVK_F9: 9, kVK_F10: 10,
        kVK_F11: 11, kVK_F12: 12, kVK_F13: 13, kVK_F14: 14, kVK_F15: 15, kVK_F16: 16, kVK_F17: 17, kVK_F18: 18,
        kVK_F19: 19, kVK_F20: 20,
    ]

    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "Return", kVK_ANSI_KeypadEnter: "Keypad Enter", kVK_Tab: "Tab",
        kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "Esc", kVK_Home: "Home", kVK_End: "End",
        kVK_PageUp: "Page Up", kVK_PageDown: "Page Down", kVK_LeftArrow: "←", kVK_RightArrow: "→",
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Help: "Help", kVK_ANSI_KeypadClear: "Clear",
    ]

    private static let keypadKeys: Set<Int> = [
        kVK_ANSI_Keypad0, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4, kVK_ANSI_Keypad5,
        kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9, kVK_ANSI_KeypadDecimal,
        kVK_ANSI_KeypadMultiply, kVK_ANSI_KeypadPlus, kVK_ANSI_KeypadDivide, kVK_ANSI_KeypadMinus, kVK_ANSI_KeypadEquals,
    ]

    /// What the key types on the current keyboard layout, with no modifiers held.
    private static func character(for keyCode: UInt16) -> String {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "" }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return "" }
            var deadKeys: UInt32 = 0
            var length = 0
            var characters = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters)
            guard status == noErr else { return "" }
            return String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        }
    }
}
