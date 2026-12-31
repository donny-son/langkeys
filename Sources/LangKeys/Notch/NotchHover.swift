import AppKit

/// Notices the pointer coming to the notch and leaving it again.
///
/// The panel over the notch lets clicks through to the menu bar while it is closed, so it gets no
/// mouse events of its own; the pointer is watched from outside instead.
final class NotchHover {
    /// Where the pointer opens the notch, and where it has to stay to keep it open.
    var openZone: () -> CGRect? = { nil }
    var stayZone: () -> CGRect? = { nil }
    var onEnter: () -> Void = {}
    var onLeave: () -> Void = {}
    /// While open: whether the pointer is in the zone, so the panel takes clicks only there.
    var onTrack: (CGPoint) -> Void = { _ in }
    /// For tests, which have no pointer of their own.
    var pointer: () -> CGPoint = { NSEvent.mouseLocation }

    /// Long enough that a pointer on its way to a menu passes by without opening anything.
    private static let enterDelay: TimeInterval = 0.09
    private static let leaveDelay: TimeInterval = 0.18

    private var monitors: [Any] = []
    private var enterTimer: Timer?
    private var trackTimer: Timer?
    private var outsideSince: Date?
    /// The notch closed under the pointer. It opens again only after the pointer has been away.
    private var mustLeaveFirst = false

    func start() {
        guard monitors.isEmpty else { return }
        // The global one sees other apps' events, the local one those of our own windows.
        let global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.pointerMoved()
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            self?.pointerMoved()
            return event
        }
        monitors = [global, local].compactMap { $0 }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        enterTimer?.invalidate()
        enterTimer = nil
        stopTracking()
    }

    func pointerMoved() {
        guard trackTimer == nil else { return }
        guard isInside(openZone()) else {
            enterTimer?.invalidate()
            enterTimer = nil
            mustLeaveFirst = false
            return
        }
        guard enterTimer == nil, !mustLeaveFirst else { return }
        enterTimer = schedule(after: Self.enterDelay, repeats: false) { [weak self] in
            guard let self else { return }
            self.enterTimer = nil
            guard self.isInside(self.openZone()) else { return }
            self.onEnter()
        }
    }

    /// Watches for the pointer to leave. A timer, because no monitor sees every move once the
    /// pointer is over a panel of an app that is not active.
    func startTracking() {
        guard trackTimer == nil else { return }
        outsideSince = nil
        trackTimer = schedule(after: 1 / 30, repeats: true) { [weak self] in self?.track() }
        track()
    }

    func stopTracking() {
        guard trackTimer != nil else { return }
        mustLeaveFirst = isInside(openZone())
        trackTimer?.invalidate()
        trackTimer = nil
    }

    private func track() {
        onTrack(pointer())
        guard !isInside(stayZone()) else {
            outsideSince = nil
            return
        }
        let since = outsideSince ?? Date()
        outsideSince = since
        if Date().timeIntervalSince(since) >= Self.leaveDelay { onLeave() }
    }

    /// The top row of pixels is at the screen's edge, which `contains` would leave out.
    private func isInside(_ zone: CGRect?) -> Bool {
        guard let zone else { return false }
        let point = pointer()
        return point.x >= zone.minX && point.x <= zone.maxX && point.y >= zone.minY
            && point.y <= zone.maxY
    }

    private func schedule(
        after interval: TimeInterval, repeats: Bool, _ action: @escaping () -> Void
    ) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: repeats) { _ in action() }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
