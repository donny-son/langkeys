import AppKit
import ApplicationServices

/// The selection and the word before the cursor in the app in front. Read only when the user asks to
/// correct a word, and only kept until that is done.
struct FocusedText {
    let element: AXUIElement
    let selected: String
    /// The text just before the cursor. Nil when something is selected, or the app does not say.
    let before: String?
    /// False in terminals and on plain web pages, where pasting does not replace the selection.
    let isEditable: Bool

    enum Answer {
        case text(FocusedText)
        /// The app does not say what is selected.
        case unknown
        case password
    }

    /// More than a correction can hold, with the marks around it.
    private static let context = 80

    /// Asks the app, which can take a while: not for the main thread.
    static func read(app: pid_t) -> Answer {
        guard let element = CaretLocator.focusedElement(app: app) else { return .unknown }
        if CaretLocator.attribute(element, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole {
            return .password
        }
        guard let range = selection(of: element) else { return .unknown }
        var isEditable = DarwinBoolean(false)
        AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &isEditable)
        if range.length > 0 {
            guard
                let selected = CaretLocator.attribute(element, kAXSelectedTextAttribute) as? String,
                !selected.isEmpty
            else { return .unknown }
            return .text(
                FocusedText(
                    element: element, selected: selected, before: nil, isEditable: isEditable.boolValue))
        }
        // Without a text field there is no cursor either, only a page.
        guard isEditable.boolValue else { return .unknown }
        let start = max(0, range.location - context)
        return .text(
            FocusedText(
                element: element, selected: "",
                before: string(in: element, CFRange(location: start, length: range.location - start)),
                isEditable: true))
    }

    /// Makes sure that the misheard word is what is selected, so that pasting replaces it. False when
    /// the text has changed since.
    func select(_ correction: Correction) -> Bool {
        guard let range = Self.selection(of: element) else { return false }
        if !correction.isSelection {
            let length = correction.original.utf16.count
            guard range.length == 0, range.location >= length else { return false }
            var word = CFRange(location: range.location - length, length: length)
            guard Self.string(in: element, word) == correction.original,
                let value = AXValueCreate(.cfRange, &word),
                AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value)
                    == .success
            else { return false }
        }
        // Browsers pass the new selection on with a delay.
        for _ in 0..<10 {
            if CaretLocator.attribute(element, kAXSelectedTextAttribute) as? String == correction.original {
                return true
            }
            usleep(30_000)
        }
        return false
    }

    private static func selection(of element: AXUIElement) -> CFRange? {
        guard let value = CaretLocator.attribute(element, kAXSelectedTextRangeAttribute),
            CFGetTypeID(value) == AXValueGetTypeID()
        else { return nil }
        var range = CFRange()
        return AXValueGetValue(value as! AXValue, .cfRange, &range) ? range : nil
    }

    private static func string(in element: AXUIElement, _ range: CFRange) -> String? {
        var range = range
        var value: CFTypeRef?
        guard range.length > 0, let parameter = AXValueCreate(.cfRange, &range),
            AXUIElementCopyParameterizedAttributeValue(
                element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &value) == .success
        else { return nil }
        return value as? String
    }
}
