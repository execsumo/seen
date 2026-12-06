import Foundation
import Carbon
import AppKit
import SeenKit

@MainActor
public final class HotkeyManager {
    private var hotkeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    
    private let coordinator: any CaptureCoordinating
    private let settings: AppSettings
    private let pipeline: PushPipeline
    
    public init(coordinator: any CaptureCoordinating, settings: AppSettings, pipeline: PushPipeline) {
        self.coordinator = coordinator
        self.settings = settings
        self.pipeline = pipeline
    }
    
    public func register() {
        // Install the event handler once; hotkey re-registration doesn't
        // require reinstalling it.
        if eventHandlerRef == nil {
            var eventType = EventTypeSpec()
            eventType.eventClass = OSType(kEventClassKeyboard)
            eventType.eventKind = OSType(kEventHotKeyPressed)

            // Unretained is safe here: Composition owns HotkeyManager for the
            // process lifetime, and unregister() tears the handler down.
            let selfPtr = Unmanaged.passUnretained(self).toOpaque()

            let handlerStatus = InstallEventHandler(GetApplicationEventTarget(), { nextHandler, theEvent, userData in
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData!).takeUnretainedValue()
                manager.hotkeyPressed()
                return noErr
            }, 1, &eventType, selfPtr, &eventHandlerRef)

            guard handlerStatus == noErr else {
                NSLog("Seen: failed to install the hotkey event handler (OSStatus \(handlerStatus))")
                return
            }
        }

        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x5345454E) // 'SEEN'
        hotKeyID.id = 1

        let keyCode = UInt32(settings.hotkeyCode)
        let modifiers = UInt32(settings.hotkeyModifiers)

        // Register the new combo *before* dropping the old one: Carbon allows
        // the same hotkey ID with a different combo, so a failed registration
        // (combo taken by another app, or an invalid combo) leaves the
        // previous hotkey in place instead of silently disabling capture.
        // Re-registering the combo already in force fails with -9878; keeping
        // the old ref is then exactly right.
        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &newRef)
        guard status == noErr, let newRef else {
            NSLog("Seen: hotkey registration failed (OSStatus \(status)); keeping the previous registration")
            return
        }

        if let oldRef = hotkeyRef {
            UnregisterEventHotKey(oldRef)
        }
        hotkeyRef = newRef
    }
    
    public func unregister() {
        if let ref = hotkeyRef {
            UnregisterEventHotKey(ref)
            hotkeyRef = nil
        }
        if let ref = eventHandlerRef {
            RemoveEventHandler(ref)
            eventHandlerRef = nil
        }
    }
    
    private func hotkeyPressed() {
        Task {
            do {
                let request = HumanCapture.request(output: settings.captureOutput)
                let result = try await coordinator.perform(request)
                // Hotkey delivers to the clipboard only: it spawns nothing under
                // Seen, so a capture never drags a child process's TCC prompts
                // onto the app. Agents pick their own output via the API/MCP/CLI.
                try await pipeline.push(result, to: .clipboard)
            } catch {
                print("Hotkey capture failed: \(error)")
            }
        }
    }
}
