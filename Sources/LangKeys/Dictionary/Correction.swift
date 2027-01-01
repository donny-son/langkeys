import Foundation

/// A misheard word in the text field that the user is about to write correctly: what the
/// keyboard's "Add to dictionary" button works on.
struct Correction: Equatable {
    /// The word as it was heard, without the marks around it.
    let heard: String
    /// The marks and spaces around it, which stay.
    let lead: String
    let tail: String
    /// The user selected it; otherwise it is the last word before the cursor.
    let isSelection: Bool

    static let maxLength = 40

    /// All of it, as it stands in the field.
    var original: String { lead + heard + tail }

    /// The selected text, or the word before the cursor. `nil` where there is no word, more
    /// than a line of the dictionary holds, or where words run together without spaces.
    init?(selected: String?, before: String?) {
        var text = selected ?? ""
        isSelection = !text.isEmpty
        if !isSelection {
            let before = before ?? ""
            let end = before.lastIndex(where: Self.isWordPart) ?? before.startIndex
            let start = before[..<end].lastIndex(where: \.isWhitespace).map(before.index(after:)) ?? before.startIndex
            text = String(before[start...])
        }
        guard !text.contains(where: \.isNewline), let first = text.firstIndex(where: Self.isWordPart),
            let last = text.lastIndex(where: Self.isWordPart)
        else { return nil }
        heard = String(text[first...last])
        lead = String(text[..<first])
        tail = String(text[text.index(after: last)...])
        guard heard.count <= Self.maxLength, heard.split(separator: " ").count <= EmojiCatalog.maxWords,
            isSelection || !heard.contains(where: \.isCJK)
        else { return nil }
    }

    private static func isWordPart(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || "+#".contains(character)
    }

    /// The line for the dictionary, or `nil` if nothing was corrected. A particle on both
    /// sides ("쿠버네티스를", "Kubernetes를") is left out: the dictionary keeps it by itself.
    func entry(writing written: String) -> LexiconEntry? {
        var spoken = heard
        var written = written.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !written.isEmpty, written != spoken else { return nil }
        if let particle = Lexicon.particles.first(where: { spoken.hasSuffix($0) && written.hasSuffix($0) }),
            spoken.count > particle.count + 1, written.count > particle.count
        {
            spoken.removeLast(particle.count)
            written.removeLast(particle.count)
        }
        return LexiconEntry(spoken: spoken, written: written)
    }
}
