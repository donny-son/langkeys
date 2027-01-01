import AppKit
import CoreGraphics

/// Watches for a modifier key that is pressed and released on its own — no other key in
/// between — and switches the input source that the user mapped to it. A key that is held on its
/// own for a while is reported as a hold instead, which starts a dictation.
final class EventTapController {
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    private var pendingKey: ModifierKey?
    private var pendingWasUsedInCombo = false

    private var holdTimer: Timer?
    /// The key whose hold was accepted by `onHoldStart` and has not ended yet.
    private var heldKey: ModifierKey?

    /// A key has been held on its own. Returning false declines, and its release is a tap again.
    var onHoldStart: ((ModifierKey) -> Bool)?
    /// The held key was let go.
    var onHoldEnd: (() -> Void)?
    /// Another key, a click or a second modifier joined the held key.
    var onHoldCancel: (() -> Void)?

    /// The user pressed a key, or clicked at this place (in AppKit's coordinates).
    var onInput: ((CGPoint?) -> Void)?

    /// Called on the main queue after a lone tap has selected an input source.
    var onSwitch: ((ModifierKey, String) -> Void)?

    var isRunning: Bool { tap != nil }

    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }
        guard AXIsProcessTrusted() else { return false }

        let mask =
            (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.rightMouseDown.rawValue)
            | (1 << CGEventType.scrollWheel.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let controller = Unmanaged<EventTapController>.fromOpaque(refcon)
                .takeUnretainedValue()
            controller.handle(type: type, event: event)
            return Unmanaged.passUnretained(event)
        }

        guard
            let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .listenOnly,
                eventsOfInterest: CGEventMask(mask),
                callback: callback,
                userInfo: Unmanaged.passUnretained(self).toOpaque()
            )
        else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.tap = tap
        self.runLoopSource = source
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
        cancelHold()
        resetPending()
    }

    private func handle(type: CGEventType, event: CGEvent) {
        // The system disables a slow tap; re-arm it instead of silently dying.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            // The release may have been missed meanwhile.
            cancelHold()
            return
        }
        // The ⌘V that inserts dictated text is ours, not a shortcut of the user's.
        if event.getIntegerValueField(.eventSourceUserData) == TextInserter.eventMarker { return }

        switch type {
        case .flagsChanged:
            handleFlagsChanged(event)
        case .scrollWheel:
            // Scrolling with a modifier (zooming) is no reason to start listening. One that is
            // already under way goes on: people scroll while they talk.
            stopHoldTimer()
        default:
            // Any real keystroke or click means the held modifier was part of a combo.
            pendingWasUsedInCombo = true
            cancelHold()
            onInput?(type == .keyDown ? nil : NSEvent.mouseLocation)
        }
    }

    private func handleFlagsChanged(_ event: CGEvent) {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard let key = ModifierKey.from(keyCode: keyCode) else {
            pendingWasUsedInCombo = true
            cancelHold()
            return
        }

        if key.isHeld(in: event.flags) {
            // Press: a second modifier going down invalidates the first.
            if pendingKey != nil && pendingKey != key {
                pendingWasUsedInCombo = true
                pendingKey = nil
                cancelHold()
                return
            }
            pendingKey = key
            pendingWasUsedInCombo = false
            // With another modifier already down this is a shortcut in the making.
            if ModifierKey.allCases.allSatisfy({ $0 == key || !$0.isHeld(in: event.flags) }) {
                startHoldTimer(for: key)
            }
        } else {
            stopHoldTimer()
            if heldKey == key {
                heldKey = nil
                resetPending()
                onHoldEnd?()
                return
            }
            let wasLoneTap = pendingKey == key && !pendingWasUsedInCombo
            resetPending()
            guard wasLoneTap, Preferences.shared.isEnabled,
                let sourceID = Preferences.shared.inputSourceID(for: key)
            else { return }
            DispatchQueue.main.async { [weak self] in
                InputSourceManager.select(id: sourceID)
                self?.onSwitch?(key, sourceID)
            }
        }
    }

    /// The keys being held belong to a shortcut that macOS kept to itself, so their release is no tap.
    func shortcutWasUsed() {
        cancelHold()
        pendingKey = nil
        pendingWasUsedInCombo = true
    }

    // MARK: - Holding

    private func startHoldTimer(for key: ModifierKey) {
        stopHoldTimer()
        let timer = Timer(timeInterval: Preferences.shared.holdSeconds, repeats: false) { [weak self] _ in
            guard let self, self.pendingKey == key, !self.pendingWasUsedInCombo else { return }
            if self.onHoldStart?(key) == true { self.heldKey = key }
        }
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    private func stopHoldTimer() {
        holdTimer?.invalidate()
        holdTimer = nil
    }

    private func cancelHold() {
        stopHoldTimer()
        guard heldKey != nil else { return }
        heldKey = nil
        // Its release must not count as a tap either.
        pendingWasUsedInCombo = true
        onHoldCancel?()
    }

    private func resetPending() {
        pendingKey = nil
        pendingWasUsedInCombo = false
    }
}
