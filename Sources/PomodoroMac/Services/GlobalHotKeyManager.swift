import AppKit
import Carbon
import Foundation

/// System-wide keyboard shortcuts using Carbon `RegisterEventHotKey` (macOS 10.15 safe, zero Accessibility prompts).
/// - `⌃⌥⌘P`: Toggle Menu Bar Popover
/// - `⌃⌥⌘S`: Start / Pause active timer (or stopwatch)
final class GlobalHotKeyManager {
    private static let signature: OSType = 0x504F4D4F // 'POMO'
    private static let popoverHotKeyID: UInt32 = 1
    private static let startPauseHotKeyID: UInt32 = 2

    private var eventHandlerRef: EventHandlerRef?
    private var popoverRef: EventHotKeyRef?
    private var startPauseRef: EventHotKeyRef?

    var onTogglePopover: (() -> Void)?
    var onStartPause: (() -> Void)?

    private(set) var isRegistered = false

    deinit {
        unregister()
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            register()
        } else {
            unregister()
        }
    }

    private func register() {
        guard !isRegistered else { return }
        var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let userData = userData, let eventRef = eventRef else { return noErr }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr else { return err }
                let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    if hotKeyID.id == GlobalHotKeyManager.popoverHotKeyID {
                        manager.onTogglePopover?()
                    } else if hotKeyID.id == GlobalHotKeyManager.startPauseHotKeyID {
                        manager.onStartPause?()
                    }
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )
        guard status == noErr else { return }

        let mods = UInt32(controlKey | optionKey | cmdKey)
        // kVK_ANSI_P = 35, kVK_ANSI_S = 1
        RegisterEventHotKey(UInt32(kVK_ANSI_P), mods, EventHotKeyID(signature: Self.signature, id: Self.popoverHotKeyID), GetApplicationEventTarget(), 0, &popoverRef)
        RegisterEventHotKey(UInt32(kVK_ANSI_S), mods, EventHotKeyID(signature: Self.signature, id: Self.startPauseHotKeyID), GetApplicationEventTarget(), 0, &startPauseRef)
        isRegistered = true
    }

    func unregister() {
        if let ref = popoverRef { UnregisterEventHotKey(ref); popoverRef = nil }
        if let ref = startPauseRef { UnregisterEventHotKey(ref); startPauseRef = nil }
        if let handler = eventHandlerRef { RemoveEventHandler(handler); eventHandlerRef = nil }
        isRegistered = false
    }
}
