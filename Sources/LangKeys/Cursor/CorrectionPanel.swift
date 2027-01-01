import AppKit

/// Where a misheard word is written correctly: a field at the word, in the look of the bubble.
///
/// It takes the keyboard without making LangKeys the active app, so the other app keeps its selection.
@MainActor
final class CorrectionPanel: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    /// Return was pressed, with what the field says.
    var onSave: ((String) -> Void)?
    /// Escape, or the keyboard went elsewhere.
    var onCancel: (() -> Void)?

    private static let height: CGFloat = 34
    private static let fieldWidth: CGFloat = 200
    private static let maxHeardWidth: CGFloat = 200

    private let panel = OverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: height))
    private let label = NSTextField(labelWithString: "")
    private let field = NSTextField()
    private var hideWork: DispatchWorkItem?
    private(set) var isEditing = false
    private var place: CaretLocator.Place?

    override init() {
        super.init()
        let content = NSView()
        content.wantsLayer = true
        content.layer?.backgroundColor = .black
        content.layer?.cornerRadius = Self.height / 2
        content.layer?.borderWidth = 1
        content.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        label.textColor = NSColor.white.withAlphaComponent(0.7)
        label.font = CaretBubble.textFont
        label.lineBreakMode = .byTruncatingMiddle
        field.font = CaretBubble.textFont
        field.textColor = .white
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self
        field.setAccessibilityLabel("Correct word")
        content.addSubview(label)
        content.addSubview(field)
        panel.contentView = content
        // The cursor and the selection have to show on black.
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.delegate = self
    }

    func edit(_ heard: String, at place: CaretLocator.Place) {
        self.place = place
        label.stringValue = heard + "  →"
        field.stringValue = heard
        layOut(showsField: true)
        panel.takesKeyboard = true
        panel.ignoresMouseEvents = false
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
        isEditing = true
    }

    /// A line that goes away by itself.
    func show(_ message: String, at place: CaretLocator.Place? = nil) {
        close()
        if let place { self.place = place }
        label.stringValue = message
        layOut(showsField: false)
        panel.orderFrontRegardless()
        let hide = DispatchWorkItem { [weak self] in self?.close() }
        hideWork = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: hide)
    }

    /// Gives the keyboard back to the app in front.
    func close() {
        isEditing = false
        hideWork?.cancel()
        panel.takesKeyboard = false
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
    }

    private func layOut(showsField: Bool) {
        hideWork?.cancel()
        label.sizeToFit()
        let limit = showsField ? Self.maxHeardWidth : 420
        let labelSize = CGSize(width: min(ceil(label.frame.width), limit), height: label.frame.height)
        let y = (Self.height - labelSize.height) / 2
        label.frame = CGRect(origin: CGPoint(x: 14, y: y), size: labelSize)
        field.isHidden = !showsField
        field.frame = CGRect(x: label.frame.maxX + 6, y: y, width: Self.fieldWidth, height: labelSize.height)
        let width = (showsField ? field.frame.maxX : label.frame.maxX) + 14

        guard let place else { return }
        let screen = CaretBubble.screen(of: place) ?? NSScreen.main?.visibleFrame ?? .zero
        let origin = CaretBubble.origin(for: place, width: width, in: screen)
        panel.setFrame(CGRect(x: origin.x, y: origin.y, width: width, height: Self.height), display: true)
    }

    func control(
        _ control: NSControl, textView: NSTextView, doCommandBy selector: Selector
    ) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): onSave?(field.stringValue)
        case #selector(NSResponder.cancelOperation(_:)): onCancel?()
        default: return false
        }
        return true
    }

    func windowDidResignKey(_ notification: Notification) {
        if isEditing { onCancel?() }
    }
}
