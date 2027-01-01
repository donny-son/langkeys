import AppKit
import SwiftUI

/// A small bubble at the text cursor: the flag of the input source after a switch, and how a
/// dictation is going.
@MainActor
final class CaretBubble: ObservableObject {
    enum Placement {
        /// The app in front has not answered yet.
        case unknown
        case placed
        /// There is no text cursor to be found.
        case none
    }

    @Published fileprivate(set) var flag = ""
    @Published fileprivate(set) var activity: Dictation.Activity?
    @Published fileprivate(set) var isShown = false
    @Published var level: Float = 0
    /// The words of a dictation so far.
    @Published var text = "" {
        didSet { if text != oldValue { updateTextWidth() } }
    }
    @Published fileprivate(set) var textWidth: CGFloat = 0
    /// From the left edge of the panel. The bubble moves inside it, so that growing and making
    /// room at the edge of the screen are one movement.
    @Published fileprivate(set) var offset: CGFloat = 0

    /// The bubble is a button that takes the last dictation back.
    @Published fileprivate(set) var offersUndo = false
    private var undo: (() -> Void)?
    /// The app the text went into.
    private var undoApp: pid_t?

    private(set) var placement = Placement.unknown
    /// During a dictation, when it becomes known whether there is a place for the bubble.
    var onPlacementChange: (() -> Void)?

    static let maxTextWidth: CGFloat = 320
    static let textFont = NSFont.systemFont(ofSize: 13, weight: .medium)
    /// The bubble without text, and the panel, which has room for the widest one.
    private static let size = CGSize(width: 96, height: 34)
    private static let panelSize = CGSize(width: size.width + maxTextWidth, height: size.height)
    private static let undoSize = CGSize(width: 82, height: size.height)
    private static let switchSeconds: TimeInterval = 1.1
    private static let undoSeconds: TimeInterval = 4
    /// Until the app has put the text in and moved its cursor.
    private static let undoDelay: TimeInterval = 0.25
    private static let followInterval: TimeInterval = 0.2

    private let locator = CaretLocator()
    private var panel: OverlayPanel?
    private var followTimer: Timer?
    private var hideWork: DispatchWorkItem?
    private var orderOutWork: DispatchWorkItem?
    private var isLocating = false
    private var lastPlace: CaretLocator.Place?
    /// Goes up with every new thing to show, so a late answer cannot bring back an old one.
    private var generation = 0

    /// The input source was switched.
    func show(flag: String) {
        // A dictation has the bubble until it is done.
        guard activity == nil else { return }
        begin(flag: flag)
        end(after: Self.switchSeconds)
    }

    private func end(after seconds: TimeInterval) {
        let hide = DispatchWorkItem { [weak self] in self?.end() }
        hideWork = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: hide)
    }

    /// A dictation went in: offers to take it back, until the user does something else.
    func offerUndo(_ undo: @escaping () -> Void) {
        end()
        self.undo = undo
        undoApp = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let asked = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.undoDelay) { [weak self] in
            guard let self, self.generation == asked, self.undo != nil else { return }
            self.text = ""
            self.offersUndo = true
            self.isLocating = false
            self.follow()
            self.locate()
            self.end(after: Self.undoSeconds)
        }
    }

    /// A key was pressed, or there was a click: ⌘Z would now take back something else. A click on
    /// the bubble itself is fine.
    func withdrawUndo(unlessAt point: CGPoint?) {
        guard undo != nil else { return }
        if let point, offersUndo, let panel, panel.isVisible, panel.frame.contains(point) { return }
        end()
    }

    fileprivate func takeBack() {
        let undo = undo
        let isSameApp = undoApp == NSWorkspace.shared.frontmostApplication?.processIdentifier
        end()
        if isSameApp { undo?() }
    }

    /// A dictation goes on: the bubble stays at the cursor, wherever that moves, until `end`.
    func show(activity: Dictation.Activity, flag: String) {
        if activity != .listening { level = 0 }
        // While the whole recording is being transcribed, the words stay.
        if activity == .opening || activity == .failed { text = "" }
        if self.activity == nil {
            begin(flag: flag)
            follow()
        }
        self.flag = flag
        self.activity = activity
    }

    private func follow() {
        let timer = Timer(timeInterval: Self.followInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.locate() }
        }
        RunLoop.main.add(timer, forMode: .common)
        followTimer = timer
    }

    func end() {
        generation += 1
        hideWork?.cancel()
        followTimer?.invalidate()
        followTimer = nil
        placement = .unknown
        undo = nil
        panel?.ignoresMouseEvents = true
        hidePanel()
    }

    private func begin(flag: String) {
        end()
        self.flag = flag
        text = ""
        offersUndo = false
        isLocating = false
        locate()
    }

    private func locate() {
        if undo != nil, undoApp != NSWorkspace.shared.frontmostApplication?.processIdentifier {
            return end()
        }
        // One question at a time: a slow app must not collect a queue of them.
        guard !isLocating else { return }
        isLocating = true
        let asked = generation
        locator.locate { [weak self] place in
            MainActor.assumeIsolated {
                guard let self, self.generation == asked else { return }
                self.isLocating = false
                self.apply(place)
            }
        }
    }

    private func apply(_ place: CaretLocator.Place?) {
        let old = placement
        if let place, let screen = Self.screen(of: place) {
            placement = .placed
            lastPlace = place
            showPanel(for: place, in: screen)
        } else {
            placement = .none
            hidePanel(keepsActivity: true)
        }
        if old != placement, activity != nil { onPlacementChange?() }
    }

    // MARK: - Position

    private static func screen(of place: CaretLocator.Place) -> CGRect? {
        let rect: CGRect
        switch place {
        case .caret(let caret): rect = caret.insetBy(dx: -1, dy: 0)
        case .field(let field): rect = field
        }
        return NSScreen.screens.first { $0.frame.intersects(rect) }?.visibleFrame
    }

    /// Above the cursor, because macOS puts its own input source sign and the candidates of the
    /// Japanese and Chinese input methods below it.
    static func origin(
        for place: CaretLocator.Place, width: CGFloat, in screen: CGRect
    ) -> CGPoint {
        var point: CGPoint
        switch place {
        case .caret(let caret):
            point = CGPoint(x: caret.minX - 6, y: caret.maxY + 2)
            if point.y + size.height > screen.maxY { point.y = caret.minY - 2 - size.height }
        case .field(let field) where field.height < 60:
            point = CGPoint(x: field.minX, y: field.maxY + 2)
            if point.y + size.height > screen.maxY { point.y = field.minY - 2 - size.height }
        case .field(let field):
            // A whole document: inside, at its lower left.
            point = CGPoint(x: field.minX + 8, y: field.minY + 8)
        }
        point.x = min(max(point.x, screen.minX), screen.maxX - width)
        point.y = min(max(point.y, screen.minY), screen.maxY - size.height)
        return point
    }

    // MARK: - Panel

    private func updateTextWidth() {
        let width = (text as NSString).size(withAttributes: [.font: Self.textFont]).width
        textWidth = min(ceil(width) + 1, Self.maxTextWidth)
        if text.isEmpty { textWidth = 0 }
        if isShown, let place = lastPlace, let screen = Self.screen(of: place) {
            showPanel(for: place, in: screen)
        }
    }

    private func showPanel(for place: CaretLocator.Place, in screen: CGRect) {
        // A button gets a panel of its own size, or the empty part would swallow clicks.
        let size = offersUndo ? Self.undoSize : Self.panelSize
        let wanted = Self.origin(
            for: place, width: offersUndo ? size.width : Self.size.width + textWidth, in: screen)
        let origin = Self.origin(for: place, width: size.width, in: screen)
        if offset != wanted.x - origin.x { offset = wanted.x - origin.x }
        orderOutWork?.cancel()
        let panel = panel ?? makePanel()
        self.panel = panel
        let frame = CGRect(origin: origin, size: size)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        panel.ignoresMouseEvents = !offersUndo
        if !panel.isVisible { panel.orderFrontRegardless() }
        isShown = true
    }

    private func hidePanel(keepsActivity: Bool = false) {
        isShown = false
        orderOutWork?.cancel()
        let orderOut = DispatchWorkItem { [weak self] in self?.panel?.orderOut(nil) }
        orderOutWork = orderOut
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: orderOut)
        if !keepsActivity { activity = nil }
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel(contentRect: NSRect(origin: .zero, size: Self.panelSize))
        let host = OverlayHostingView(rootView: CaretBubbleView(bubble: self))
        host.frame = NSRect(origin: .zero, size: Self.panelSize)
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }
}

private struct CaretBubbleView: View {
    @ObservedObject var bubble: CaretBubble

    var body: some View {
        HStack(spacing: 6) {
            if bubble.offersUndo {
                undoButton
            } else {
                Text(bubble.flag)
                    .font(.system(size: 15))
                    .foregroundStyle(.white)
            }
            if let activity = bubble.activity {
                DictationIndicator(activity: activity, level: CGFloat(bubble.level))
                    .frame(width: 22)
            }
            if !bubble.text.isEmpty { words }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        // Black like the notch, with an edge that shows on a dark background.
        .background(Capsule().fill(.black))
        .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
        .scaleEffect(bubble.isShown ? 1 : 0.7, anchor: .bottomLeading)
        .opacity(bubble.isShown ? 1 : 0)
        .animation(.easeOut(duration: 0.14), value: bubble.isShown)
        .animation(.easeOut(duration: 0.14), value: bubble.activity == nil)
        .animation(.easeOut(duration: 0.18), value: bubble.textWidth)
        .padding(4)
        .offset(x: bubble.offset)
        .animation(.easeOut(duration: 0.18), value: bubble.offset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var undoButton: some View {
        Button(action: bubble.takeBack) {
            Label("Undo", systemImage: "arrow.uturn.backward")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .fixedSize()
                .frame(height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// One line. When it is full the newest words stay and the oldest fade out on the left.
    private var words: some View {
        let isFull = bubble.textWidth >= CaretBubble.maxTextWidth
        return Text(bubble.text.replacingOccurrences(of: "\n", with: "↵"))
            .font(Font(CaretBubble.textFont))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .frame(width: bubble.textWidth, alignment: isFull ? .trailing : .leading)
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(isFull ? 0 : 1), location: 0),
                        .init(color: .black, location: 0.12),
                    ], startPoint: .leading, endPoint: .trailing))
            .padding(.trailing, 4)
    }
}
