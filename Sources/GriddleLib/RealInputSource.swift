import Cocoa

/// Detects a tap of the modifier keys: pressed and released with no other key in between.
struct ModifierTapDetector {
    private var held = false
    private var armed = false

    /// Call on every modifier change with whether all the required modifiers are down.
    /// Returns true when that completes a tap.
    mutating func modifiersChanged(held nowHeld: Bool) -> Bool {
        defer { held = nowHeld }
        if nowHeld {
            // Only arm on the initial press, so that pressing or releasing Shift while the
            // modifiers stay down doesn't undo a cancel.
            if !held { armed = true }
            return false
        }
        defer { armed = false }
        return armed
    }

    /// Call when the modifiers turn out to be part of a shortcut.
    mutating func cancel() {
        armed = false
    }
}

/// Real input source that uses NSEvent modifier monitoring and CGEvent tap.
public class RealInputSource: InputSource {
    private var modifierKeys: [String]
    private var tapDetector = ModifierTapDetector()
    private var lastShiftHeld = false
    private var flagsMonitor: Any?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private weak var handler: InputHandler?

    public init(modifierKeys: [String]) {
        self.modifierKeys = modifierKeys
    }

    public func update(modifierKeys: [String]) {
        self.modifierKeys = modifierKeys
    }

    public func cancelModifierTap() {
        tapDetector.cancel()
    }

    // MARK: - InputSource Protocol

    public func start(handler: InputHandler) {
        self.handler = handler
        flagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
        }
        installEventTap()
    }

    public func stop() {
        if let monitor = flagsMonitor {
            NSEvent.removeMonitor(monitor)
            flagsMonitor = nil
        }
        removeEventTap()
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        let requiredFlags = HotkeyManager.nsModifierFlags(from: modifierKeys)
        let currentFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let modifiersHeld = currentFlags.contains(requiredFlags)

        if tapDetector.modifiersChanged(held: modifiersHeld) {
            handler?.handleModifierTap()
        }

        let shiftHeld = currentFlags.contains(.shift)
        if shiftHeld != lastShiftHeld {
            lastShiftHeld = shiftHeld
            handler?.handleShiftFlagsChanged(held: shiftHeld)
        }
    }

    // MARK: - CGEvent Tap

    private func installEventTap() {
        let eventMask = (1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: RealInputSource.eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }

        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    /// The system releases the event it passed in, so pass it back unretained; retaining it here
    /// would leak one event per key press.
    static let eventTapCallback: CGEventTapCallBack = { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
        guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
        let source = Unmanaged<RealInputSource>.fromOpaque(refcon).takeUnretainedValue()

        guard type == .keyDown else {
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = source.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
            }
            return Unmanaged.passUnretained(event)
        }

        // Any key press means the modifiers are part of a shortcut, ours or another app's.
        source.cancelModifierTap()

        guard let handler = source.handler else { return Unmanaged.passUnretained(event) }

        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let shiftHeld = CGEventFlags(rawValue: event.flags.rawValue & CGEventFlags.maskShift.rawValue).contains(.maskShift)

        let consumed = handler.handleKeyDown(keyCode: keyCode, shiftHeld: shiftHeld)
        return consumed ? nil : Unmanaged.passUnretained(event)
    }

    private func removeEventTap() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        eventTap = nil
        runLoopSource = nil
    }
}
