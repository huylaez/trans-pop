import Carbon.HIToolbox
import Foundation

enum HotKeyError: LocalizedError {
    case invalidShortcut
    case handlerInstallFailed(OSStatus)
    case registrationFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidShortcut:
            "A shortcut needs at least one of ⌃, ⌥ or ⌘."
        case .handlerInstallFailed(let status):
            "Could not listen for hotkeys (error \(status))."
        case .registrationFailed(let status) where status == OSStatus(eventHotKeyExistsErr):
            "This shortcut is used by another app."
        case .registrationFailed(let status):
            "The shortcut could not be registered (error \(status))."
        }
    }
}

/// The app's global hotkeys.
nonisolated enum HotKeyAction: UInt32, CaseIterable, Sendable {
    /// ⌥D: translate the selected text.
    case translateSelection = 1
    /// ⌥⇧D: draw a box on screen and translate the text in it.
    case translateArea = 2
    /// ⌥E: open the action menu at the pointer.
    case actionMenu = 3
}

/// Registers global hotkeys with the Carbon Event Manager and calls back on the main actor.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    /// 'TPop': identifies this app's hotkeys in Carbon events.
    private static let signature: OSType = 0x54506F70

    private var hotKeyRefs: [HotKeyAction: EventHotKeyRef] = [:]
    private var handlers: [HotKeyAction: () -> Void] = [:]
    private var handlerRef: EventHandlerRef?

    private init() {}

    /// Registers `shortcut` for `action`, replacing that action's previous hotkey.
    func register(_ shortcut: Shortcut, for action: HotKeyAction, onPress: @escaping () -> Void) throws {
        guard shortcut.isValid else { throw HotKeyError.invalidShortcut }
        try installHandlerIfNeeded()
        unregister(action)

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            EventHotKeyID(signature: Self.signature, id: action.rawValue),
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else { throw HotKeyError.registrationFailed(status) }
        hotKeyRefs[action] = ref
        handlers[action] = onPress
    }

    func unregister(_ action: HotKeyAction) {
        if let ref = hotKeyRefs.removeValue(forKey: action) {
            UnregisterEventHotKey(ref)
        }
        handlers[action] = nil
    }

    func unregisterAll() {
        HotKeyAction.allCases.forEach(unregister)
    }

    fileprivate func handle(_ id: EventHotKeyID) {
        guard id.signature == Self.signature, let action = HotKeyAction(rawValue: id.id) else { return }
        handlers[action]?()
    }

    private func installHandlerIfNeeded() throws {
        guard handlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyEventHandler,
            1,
            &eventType,
            userData,
            &handlerRef
        )
        guard status == noErr else { throw HotKeyError.handlerInstallFailed(status) }
    }
}

/// Carbon delivers hotkey events on the main thread.
private nonisolated func hotKeyEventHandler(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr else { return status }
    let pointer = UInt(bitPattern: userData)
    MainActor.assumeIsolated {
        guard let raw = UnsafeMutableRawPointer(bitPattern: pointer) else { return }
        let center = Unmanaged<HotKeyCenter>.fromOpaque(raw).takeUnretainedValue()
        center.handle(hotKeyID)
    }
    return noErr
}
