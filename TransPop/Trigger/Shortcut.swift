import AppKit
import Carbon.HIToolbox

/// A global keyboard shortcut: one key plus modifier keys.
nonisolated struct Shortcut: Codable, Equatable, Hashable, Sendable {
    static let supportedModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    /// ⌥D: the default hotkey.
    static let `default` = Shortcut(keyCode: UInt32(kVK_ANSI_D), modifiers: [.option])
    /// ⌃⌥D: used when the system rejects the default.
    static let fallback = Shortcut(keyCode: UInt32(kVK_ANSI_D), modifiers: [.control, .option])

    /// Virtual key code (`kVK_*`), layout-independent.
    let keyCode: UInt32
    private let modifierFlagsRawValue: UInt

    init(keyCode: UInt32, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        self.modifierFlagsRawValue = modifiers.intersection(Self.supportedModifiers).rawValue
    }

    var modifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifierFlagsRawValue)
    }

    /// At least one of ⌃ ⌥ ⌘ is required; no-modifier and Shift-only shortcuts are rejected.
    var isValid: Bool {
        !modifiers.intersection([.control, .option, .command]).isEmpty
    }

    /// Modifier mask in the format `RegisterEventHotKey` expects.
    var carbonModifiers: UInt32 {
        var result: UInt32 = 0
        if modifiers.contains(.command) { result |= UInt32(cmdKey) }
        if modifiers.contains(.option) { result |= UInt32(optionKey) }
        if modifiers.contains(.control) { result |= UInt32(controlKey) }
        if modifiers.contains(.shift) { result |= UInt32(shiftKey) }
        return result
    }

    /// Human-readable form in the standard macOS order, e.g. "⌃⌥⇧⌘D".
    var displayString: String {
        var symbols = ""
        if modifiers.contains(.control) { symbols += "⌃" }
        if modifiers.contains(.option) { symbols += "⌥" }
        if modifiers.contains(.shift) { symbols += "⇧" }
        if modifiers.contains(.command) { symbols += "⌘" }
        return symbols + KeyNames.name(for: keyCode)
    }

    /// Key equivalent for an `NSMenuItem`, or nil when the key has no simple character.
    var menuKeyEquivalent: String? {
        guard KeyNames.specialKeyNames[keyCode] == nil,
              let character = KeyNames.character(for: keyCode) else { return nil }
        return character.lowercased()
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case keyCode
        case modifierFlagsRawValue = "modifiers"
    }
}

/// Display names for virtual key codes, using the current keyboard layout for character keys.
nonisolated enum KeyNames {
    static let specialKeyNames: [UInt32: String] = [
        UInt32(kVK_Return): "↩",
        UInt32(kVK_Tab): "⇥",
        UInt32(kVK_Space): "Space",
        UInt32(kVK_Delete): "⌫",
        UInt32(kVK_ForwardDelete): "⌦",
        UInt32(kVK_Escape): "⎋",
        UInt32(kVK_LeftArrow): "←",
        UInt32(kVK_RightArrow): "→",
        UInt32(kVK_UpArrow): "↑",
        UInt32(kVK_DownArrow): "↓",
        UInt32(kVK_Home): "↖",
        UInt32(kVK_End): "↘",
        UInt32(kVK_PageUp): "⇞",
        UInt32(kVK_PageDown): "⇟",
        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3", UInt32(kVK_F4): "F4",
        UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6", UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8",
        UInt32(kVK_F9): "F9", UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12",
    ]

    static func name(for keyCode: UInt32) -> String {
        if let special = specialKeyNames[keyCode] { return special }
        if let character = character(for: keyCode) { return character.uppercased() }
        return "Key \(keyCode)"
    }

    /// The character the key produces without modifiers in the current keyboard layout.
    static func character(for keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        let layoutData = Unmanaged<CFData>.fromOpaque(layoutPointer).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var characters = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = layoutData.withUnsafeBytes { buffer -> OSStatus in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else {
                return OSStatus(paramErr)
            }
            return UCKeyTranslate(
                layout,
                UInt16(keyCode),
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                characters.count,
                &length,
                &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        let string = String(utf16CodeUnits: characters, count: length)
        return string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : string
    }
}

/// Persists the user's shortcut in `UserDefaults`.
final class ShortcutStore {
    private let defaults: UserDefaults
    private let shortcutKey = "hotkey.shortcut"
    private let noteKey = "hotkey.registrationNote"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> Shortcut {
        guard let data = defaults.data(forKey: shortcutKey),
              let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data),
              shortcut.isValid else {
            return .default
        }
        return shortcut
    }

    func save(_ shortcut: Shortcut) {
        guard let data = try? JSONEncoder().encode(shortcut) else { return }
        defaults.set(data, forKey: shortcutKey)
    }

    /// Why the saved shortcut could not be used, shown in Settings (nil when everything is fine).
    var registrationNote: String? {
        get { defaults.string(forKey: noteKey) }
        set { defaults.set(newValue, forKey: noteKey) }
    }
}
