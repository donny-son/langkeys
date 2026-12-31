import AppKit
import SwiftUI

/// Shows a flag sliding out of one side of the notch, then tucks it back in.
final class NotchHUD: ObservableObject {
    @Published private(set) var flag: String?
    @Published private(set) var side: NotchSide = .left
    @Published private(set) var isExpanded = false
    /// What the dictation indicator beside the flag shows; nil hides it.
    @Published private(set) var activity: Dictation.Activity?
    /// How loud the microphone is, 0...1.
    @Published var level: Float = 0
    /// The pointer is at the notch, and the body has grown into a small panel.
    @Published private(set) var isOpen = false
    /// Name of the current input source, for the open panel.
    @Published private(set) var sourceName = ""

    /// Asks for what the open panel should say.
    var currentSourceProvider: (() -> (flag: String, name: String)?)?
    var onOpenSettings: (() -> Void)?
    let hover = NotchHover()

    /// Asks for the flag that should be pinned right now, after the panel had to be rebuilt.
    var pinnedFlagProvider: (() -> (flag: String, side: NotchSide)?)?

    private var panel: OverlayPanel?
    private var geometry: NotchGeometry?
    private var collapseWork: DispatchWorkItem?
    private var orderOutWork: DispatchWorkItem?
    private var hasLaidOut = false

    init() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        hover.openZone = { [weak self] in self?.openZone }
        hover.stayZone = { [weak self] in self?.geometry?.openFrame.insetBy(dx: -10, dy: -10) }
        hover.onEnter = { [weak self] in self?.open() }
        hover.onLeave = { [weak self] in self?.close() }
        hover.onTrack = { [weak self] point in
            guard let self, let panel = self.panel, let geometry = self.geometry else { return }
            // The panel is larger than the body, and must not take the clicks around it.
            // One point more, or the row of pixels at the screen's edge would not count.
            let ignores = !geometry.openFrame.insetBy(dx: -1, dy: -1).contains(point)
            if panel.ignoresMouseEvents != ignores { panel.ignoresMouseEvents = ignores }
        }
    }

    // MARK: - Opening under the pointer

    /// Whether the pointer opens the notch at all.
    func setOpensOnHover(_ opens: Bool) {
        if opens {
            hover.start()
        } else {
            hover.stop()
            close()
        }
    }

    private var openZone: CGRect? {
        guard activity == nil, let geometry = geometry ?? NotchGeometry.current() else { return nil }
        // Without a notch there is only something to approach while the flag is out.
        guard geometry.hasPhysicalNotch || isExpanded else { return nil }
        // A little beyond the body below, and hardly at the sides, where menus are.
        let body = geometry.closedFrame(wing: isExpanded ? geometry.wingWidth : 0, side: side)
        return CGRect(x: body.minX - 3, y: body.minY - 6, width: body.width + 6, height: body.height + 6)
    }

    func open() {
        guard !isOpen, activity == nil, let panel = ensurePanel() else { return }
        orderOutWork?.cancel()
        panel.orderFrontRegardless()
        hover.startTracking()
        afterFirstLayout { [weak self] in
            guard let self, self.activity == nil else { return }
            if let source = self.currentSourceProvider?() {
                self.flag = source.flag
                self.sourceName = source.name
            }
            self.isOpen = true
        }
    }

    func close() {
        hover.stopTracking()
        panel?.ignoresMouseEvents = true
        guard isOpen else { return }
        isOpen = false
        if !isExpanded { scheduleOrderOut() }
    }

    func openSettings() {
        close()
        onOpenSettings?()
    }

    /// Lets the hosting view lay out closed once, so the first change animates too.
    private func afterFirstLayout(_ action: @escaping () -> Void) {
        guard !hasLaidOut else { return action() }
        hasLaidOut = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: action)
    }

    func show(flag: String, on side: NotchSide) {
        // A dictation keeps the notch until it is done.
        guard activity == nil else { return }
        present(flag: flag, on: side)
    }

    /// Shows a dictation beside the flag of its language, whatever the dwell settings are.
    func show(activity: Dictation.Activity, flag: String, on side: NotchSide) {
        close()
        if activity != .listening { level = 0 }
        self.activity = activity
        present(flag: flag, on: side)
    }

    /// Takes the dictation indicator away again and tucks the flag in.
    func endActivity() {
        guard activity != nil else { return }
        activity = nil
        scheduleCollapse(after: 0)
    }

    private func present(flag: String, on side: NotchSide) {
        guard let panel = ensurePanel() else { return }

        collapseWork?.cancel()
        orderOutWork?.cancel()
        panel.orderFrontRegardless()

        let expand = { [weak self] in
            guard let self else { return }
            self.flag = flag
            self.side = side
            if self.isOpen, let source = self.currentSourceProvider?() { self.sourceName = source.name }
            self.isExpanded = true
            self.scheduleCollapse()
        }

        // Swapping sides mid-flight would slide the body across the notch; tuck in first so
        // only one flag is ever out.
        if isExpanded && side != self.side {
            isExpanded = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: expand)
        } else {
            if !hasLaidOut {
                self.flag = flag
                self.side = side
            }
            afterFirstLayout(expand)
        }
    }

    private func scheduleCollapse() {
        collapseWork?.cancel()
        // Pinned mode: the flag is the user's indicator of the current input mode, so it
        // stays out until something replaces it. A dictation stays until it is over.
        guard !Preferences.shared.flagStaysVisible, activity == nil else { return }
        scheduleCollapse(after: Preferences.shared.flagDwellSeconds)
    }

    private func scheduleCollapse(after delay: TimeInterval) {
        collapseWork?.cancel()
        let collapse = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.isExpanded = false
            self.scheduleOrderOut()
        }
        collapseWork = collapse
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: collapse)
    }

    /// Keeps the panel around until the body has finished springing back, otherwise the flag
    /// vanishes mid-animation.
    ///
    /// The flag stays set: clearing it would tear the view out of the hierarchy and break the
    /// slide-out on the next show.
    private func scheduleOrderOut() {
        orderOutWork?.cancel()
        let orderOut = DispatchWorkItem { [weak self] in
            guard let self, !self.isOpen, !self.isExpanded else { return }
            self.panel?.orderOut(nil)
        }
        orderOutWork = orderOut
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: orderOut)
    }

    /// Re-evaluates the timer after the dwell settings change: start tucking in a pinned flag
    /// that should no longer be pinned, or cancel a countdown that should now hold.
    func applyDwellSettings() {
        guard isExpanded else { return }
        scheduleCollapse()
    }

    func hideImmediately() {
        guard activity == nil else { return }
        collapseWork?.cancel()
        orderOutWork?.cancel()
        isExpanded = false
        // An open notch goes away when the pointer leaves it.
        if !isOpen { panel?.orderOut(nil) }
    }

    // MARK: - Panel lifecycle

    private func ensurePanel() -> OverlayPanel? {
        if let panel, geometry != nil { return panel }
        guard let geometry = NotchGeometry.current() else { return nil }

        let frame = NSRect(origin: geometry.panelOrigin, size: geometry.panelSize)
        let panel = OverlayPanel(contentRect: frame)
        let host = NotchHostingView(rootView: NotchHUDView(hud: self, geometry: geometry))
        host.frame = NSRect(origin: .zero, size: geometry.panelSize)
        panel.contentView = host
        panel.setFrame(frame, display: false)

        self.panel = panel
        self.geometry = geometry
        return panel
    }

    @objc private func screenParametersChanged() {
        // Notch metrics are per-display; rebuild rather than stretch the old panel.
        activity = nil
        close()
        hideImmediately()
        panel?.close()
        panel = nil
        hasLaidOut = false
        geometry = nil

        guard let pinned = pinnedFlagProvider?() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.show(flag: pinned.flag, on: pinned.side)
        }
    }
}

/// Takes the first click. LangKeys is never the active app when the notch is used, and a view
/// otherwise spends that click on activating it.
private final class NotchHostingView: NSHostingView<NotchHUDView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
