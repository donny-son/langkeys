import AppKit
import ApplicationServices

/// Finds the text cursor of whatever app has the keyboard, through the Accessibility permission.
///
/// Only positions and roles are read, never the text. `FocusedText` does that, when asked to.
final class CaretLocator {
    enum Place: Equatable {
        /// The cursor itself, in AppKit's screen coordinates.
        case caret(CGRect)
        /// The app does not say where the cursor is, only which text field it is in.
        case field(CGRect)
    }

    /// Asking can take as long as the other app wants, so it never happens on the main thread.
    private let queue = DispatchQueue(label: "so.dou.langkeys.caret", qos: .userInitiated)

    init() {
        // On the system-wide element this sets the limit for every request of this process.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.1)
    }

    /// Answers on the main queue; nil when there is no text cursor, or no telling where it is.
    /// Call it on the main thread.
    func locate(_ completion: @escaping (Place?) -> Void) {
        let app = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let screens = NSScreen.screens.map(\.frame)
        queue.async {
            let place = Self.focusedElement(app: app).flatMap { Self.place(in: $0, screens: screens) }
            DispatchQueue.main.async { completion(place) }
        }
    }

    static func focusedElement(app: pid_t?) -> AXUIElement? {
        // System-wide first: Spotlight and other panels have the keyboard without being in front.
        if let element = element(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute) {
            return element
        }
        return app.flatMap { element(AXUIElementCreateApplication($0), kAXFocusedUIElementAttribute) }
    }

    private static let textRoles: Set<String> = [
        kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole,
    ]

    private static func place(in element: AXUIElement, screens: [CGRect]) -> Place? {
        let role = attribute(element, kAXRoleAttribute) as? String ?? ""
        let subrole = attribute(element, kAXSubroleAttribute) as? String
        guard subrole != kAXSecureTextFieldSubrole else { return nil }

        let isText = textRoles.contains(role)
        if let caret = caret(in: element, isText: isText) {
            let rect = flipped(caret, screens: screens)
            if isUsable(rect, screens: screens) { return .caret(rect) }
        }
        guard isText, let frame = frame(of: element) else { return nil }
        let rect = flipped(frame, screens: screens)
        return screens.contains { $0.intersects(rect) } ? .field(rect) : nil
    }

    /// Apps answer "success" with an empty rectangle when they do not know.
    static func isUsable(_ caret: CGRect, screens: [CGRect]) -> Bool {
        caret.height >= 4 && caret.height <= 300
            && screens.contains { $0.contains(CGPoint(x: caret.minX, y: caret.midY)) }
    }

    private static func caret(in element: AXUIElement, isText: Bool) -> CGRect? {
        if let value = attribute(element, kAXSelectedTextRangeAttribute),
            CFGetTypeID(value) == AXValueGetTypeID()
        {
            var range = CFRange()
            AXValueGetValue(value as! AXValue, .cfRange, &range)
            // A selection outside a text field is somebody reading, not writing.
            guard isText || range.length == 0 else { return nil }
            let own = bounds(element, kAXBoundsForRangeParameterizedAttribute, value)
                .flatMap { $0.height > 0 ? $0 : nil }
            guard range.length == 0 else { return own }
            let neighbour = neighbour(of: range.location, in: element)
            // Some apps know where characters are, but not where an empty range is.
            guard let own else { return neighbour }
            return corrected(own, neighbour: neighbour, frame: frame(of: element))
        }
        // WebKit's own way, for editable parts of a page that are not plain fields.
        if let markers = attribute(element, "AXSelectedTextMarkerRange") {
            return bounds(element, "AXBoundsForTextMarkerRange", markers)
        }
        return nil
    }

    /// Where the cursor is according to the character after it, or else the one before it.
    private static func neighbour(of location: CFIndex, in element: AXUIElement) -> CGRect? {
        func character(at index: CFIndex) -> CGRect? {
            var range = CFRange(location: index, length: 1)
            guard index >= 0, let value = AXValueCreate(.cfRange, &range),
                let rect = bounds(element, kAXBoundsForRangeParameterizedAttribute, value),
                rect.height > 0
            else { return nil }
            return rect
        }
        if let after = character(at: location) {
            return CGRect(x: after.minX, y: after.minY, width: 0, height: after.height)
        }
        return character(at: location - 1).map {
            CGRect(x: $0.maxX, y: $0.minY, width: 0, height: $0.height)
        }
    }

    /// AppKit's text views put an empty range exactly one line too high (macOS 27). All of these
    /// count from the top.
    static func corrected(_ caret: CGRect, neighbour: CGRect?, frame: CGRect?) -> CGRect {
        let isAboveNeighbour = neighbour.map {
            abs($0.minX - caret.minX) < 2 && abs($0.minY - caret.maxY) < 2
        } ?? false
        // An empty text has no neighbour, but then the cursor ends up outside the view.
        let isAboveFrame = frame.map { caret.maxY <= $0.minY + 1 } ?? false
        return isAboveNeighbour || isAboveFrame ? caret.offsetBy(dx: 0, dy: caret.height) : caret
    }

    // MARK: - Accessibility calls

    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
            return nil
        }
        return value
    }

    private static func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(parent, name), CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return (value as! AXUIElement)
    }

    private static func bounds(
        _ element: AXUIElement, _ name: String, _ parameter: CFTypeRef
    ) -> CGRect? {
        var value: CFTypeRef?
        guard
            AXUIElementCopyParameterizedAttributeValue(element, name as CFString, parameter, &value)
                == .success,
            let value, CFGetTypeID(value) == AXValueGetTypeID()
        else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(value as! AXValue, .cgRect, &rect) ? rect : nil
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let position = attribute(element, kAXPositionAttribute),
            let size = attribute(element, kAXSizeAttribute),
            CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var rect = CGRect.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin)
        AXValueGetValue(size as! AXValue, .cgSize, &rect.size)
        return rect.height > 0 && rect.width > 0 ? rect : nil
    }

    /// Accessibility counts from the top left of the main display, AppKit from its bottom left.
    /// The main display is the first screen.
    static func flipped(_ rect: CGRect, screens: [CGRect]) -> CGRect {
        CGRect(
            x: rect.minX, y: (screens.first?.maxY ?? 0) - rect.maxY, width: rect.width,
            height: rect.height)
    }
}
