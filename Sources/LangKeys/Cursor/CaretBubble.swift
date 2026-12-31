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

    private(set) var placement = Placement.unknown
    /// During a dictation, when it becomes known whether there is a place for the bubble.
    var onPlacementChange: (() -> Void)?

    private static let size = CGSize(width: 96, height: 34)
    private static let switchSeconds: TimeInterval = 1.1
    private static let followInterval: TimeInterval = 0.2

    private let locator = CaretLocator()
    private var panel: OverlayPanel?
    private var followTimer: Timer?
    private var hideWork: DispatchWorkItem?
    private var orderOutWork: DispatchWorkItem?
    private var isLocating = false
    /// Goes up with every new thing to show, so a late answer cannot bring back an old one.
    private var generation = 0

    /// The input source was switched.
    func show(flag: String) {
        // A dictation has the bubble until it is done.
        guard activity == nil else { return }
        begin(flag: flag)
        let hide = DispatchWorkItem { [weak self] in self?.end() }
        hideWork = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.switchSeconds, execute: hide)
    }

    /// A dictation goes on: the bubble stays at the cursor, wherever that moves, until `end`.
    func show(activity: Dictation.Activity, flag: String) {
        if activity != .listening { level = 0 }
        if self.activity == nil {
            begin(flag: flag)
            let timer = Timer(timeInterval: Self.followInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.locate() }
            }
            RunLoop.main.add(timer, forMode: .common)
            followTimer = timer
        }
        self.flag = flag
        self.activity = activity
    }

    func end() {
        generation += 1
        hideWork?.cancel()
        followTimer?.invalidate()
        followTimer = nil
        placement = .unknown
        hidePanel()
    }

    private func begin(flag: String) {
        end()
        self.flag = flag
        isLocating = false
        locate()
    }

    private func locate() {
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
            showPanel(at: Self.origin(for: place, in: screen))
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
    static func origin(for place: CaretLocator.Place, in screen: CGRect) -> CGPoint {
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
        point.x = min(max(point.x, screen.minX), screen.maxX - size.width)
        point.y = min(max(point.y, screen.minY), screen.maxY - size.height)
        return point
    }

    // MARK: - Panel

    private func showPanel(at origin: CGPoint) {
        orderOutWork?.cancel()
        let panel = panel ?? makePanel()
        self.panel = panel
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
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
        let panel = OverlayPanel(contentRect: NSRect(origin: .zero, size: Self.size))
        let host = NSHostingView(rootView: CaretBubbleView(bubble: self))
        host.frame = NSRect(origin: .zero, size: Self.size)
        panel.contentView = host
        return panel
    }
}

private struct CaretBubbleView: View {
    @ObservedObject var bubble: CaretBubble

    var body: some View {
        HStack(spacing: 6) {
            Text(bubble.flag)
                .font(.system(size: 15))
                .foregroundStyle(.white)
            if let activity = bubble.activity {
                DictationIndicator(activity: activity, level: CGFloat(bubble.level))
                    .frame(width: 22)
            }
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
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
