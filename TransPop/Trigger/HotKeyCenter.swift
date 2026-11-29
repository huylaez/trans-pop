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

/// Registers one global hotkey with the Carbon Event Manager and calls back on the main actor.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    /// 'TPop': identifies this app's hotkeys in Carbon events.
    private static let signature: OSType = 0x54506F70
    private static let hotKeyID: UInt32 = 1

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var onPress: (() -> Void)?

    private init() {}

    /// Replaces any previously registered hotkey.
    func register(_ shortcut: Shortcut, onPress: @escaping () -> Void) throws {
        guard shortcut.isValid else { throw HotKeyError.invalidShortcut }
        try installHandlerIfNeeded()
        unregister()

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            EventHotKeyID(signature: Self.signature, id: Self.hotKeyID),
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else { throw HotKeyError.registrationFailed(status) }
        hotKeyRef = ref
        self.onPress = onPress
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        hotKeyRef = nil
        onPress = nil
    }

    fileprivate func handle(_ id: EventHotKeyID) {
        guard id.signature == Self.signature, id.id == Self.hotKeyID else { return }
        onPress?()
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
