import Foundation

/// Filling the dictionary with the help of an assistant the user already has: the app hands
/// out a prompt, the assistant answers with lines, the user pastes them back.
enum LexiconImport {
    /// What separates the heard form from the written one. The prompt asks for "->";
    /// assistants also write the others.
    private static let separators = ["->", "→", "=>", "⇒"]
    static let maxLines = 500
    static let maxSpoken = 40
    static let maxWritten = 80

    /// The instruction to paste into an assistant, for the user's two languages.
    static func prompt(for languages: [Language]) -> String {
        let names = languages.map(\.name).joined(separator: " and ")
        let korean = languages.contains(.korean)
        var rules = [String]()
        if korean {
            rules += [
                "The left side is the heard form, in the script of the language it sounds like. A Korean speaker saying \"Kubernetes\" is heard as 쿠버네티스, so: 쿠버네티스 -> Kubernetes",
                "If a word can be heard in several ways, give each its own line (깃헙 -> GitHub and 깃허브 -> GitHub).",
                "Include forms misheard in English too (kates -> k8s).",
                "Left side: one to four words, no punctuation, and no particle or ending (쿠버네티스, not 쿠버네티스를). The app keeps the particle by itself.",
            ]
        } else {
            rules += [
                "The left side is the heard form: the ordinary words a speech model writes when it does not know the term (kates -> k8s, post gress -> Postgres).",
                "If a word can be heard in several ways, give each its own line.",
                "Left side: one to four words, no punctuation.",
            ]
        }
        rules += [
            "Leave out terms a speech model already writes correctly, and left sides that are ordinary words I would also say with their usual meaning.",
            "Only whole words are replaced, so never give a part of a word.",
        ]
        let examples = korean ? "쿠버네티스 -> Kubernetes\n깃헙 -> GitHub\nkates -> k8s" : "kates -> k8s\npost gress -> Postgres"
        let emojiExample = korean ? "로켓 이모지 -> 🚀" : "rocket emoji -> 🚀"
        return """
            I use LangKeys, an app that transcribes my speech on my Mac. I speak \(names), often mixed in one sentence. It has a dictionary that replaces words after transcription, and I want you to fill it with words a speech model gets wrong for me and emoji I use.

            List the names and terms I am likely to dictate that a speech model would misspell: people, companies, products, places, project names, technical terms, abbreviations. Use what you know about me and my work from our conversations, your memory and any files you can see.

            Look through my own messages and writing for any emoji I use, including skin tone variants and joined emoji. For each one you find, give a natural voice command in each of my two languages. Include “emoji” or its local equivalent in every command so ordinary words stay unchanged. Put the exact emoji on the right, preserving the full sequence. Skip emoji you have only seen in your replies or in these instructions.

            If you know too little about me, ask three short questions about my work and tools, names I mention often, and emoji I use. Wait for my answers.

            For names and terms, pair the likely transcription with the spelling I want. Follow these rules.

            \(rules.map { "- " + $0 }.joined(separator: "\n"))

            Answer with one code block and nothing but the lines in it, one mapping per line, at most 100 lines, in exactly this form:

            ```
            \(examples)
            \(emojiExample)
            ```
            """
    }

    /// The lines of an assistant's answer. Whatever is not a line ("Here is your list",
    /// code fences, empty lines) is passed over; a later line for the same heard form
    /// takes the earlier one's place.
    static func parse(_ text: String) -> [LexiconEntry] {
        var entries: [LexiconEntry] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            // "- ", "* ", "• " and "12. " in front of a line.
            if let match = line.range(of: #"^([-*•]|\d+[.)])\s+"#, options: .regularExpression) {
                line.removeSubrange(match)
            }
            guard
                let cut = separators.compactMap({ line.range(of: $0) }).min(by: { $0.lowerBound < $1.lowerBound })
            else { continue }
            let spoken = unwrap(String(line[..<cut.lowerBound]))
            let written = unwrap(String(line[cut.upperBound...]))
            guard !spoken.isEmpty, !written.isEmpty, spoken.count <= maxSpoken, written.count <= maxWritten else { continue }
            entries.removeAll { $0.spoken.caseInsensitiveCompare(spoken) == .orderedSame }
            entries.append(LexiconEntry(spoken: spoken, written: written))
            if entries.count == maxLines { break }
        }
        return entries
    }

    /// The lines for another copy of LangKeys, or for Bilingual on a phone; `parse` reads them.
    static func lines(_ entries: [LexiconEntry]) -> String {
        entries.map { "\(wrap($0.spoken)) -> \(wrap($0.written))" }.joined(separator: "\n")
    }

    /// Quotation marks that belong to the text would be taken for ones around it.
    private static func wrap(_ text: String) -> String {
        unwrap(text) == text ? text : "`\(text)`"
    }

    /// Without the spaces, and without the backticks or quotation marks around it.
    private static func unwrap(_ text: String) -> String {
        let text = text.trimmingCharacters(in: .whitespaces)
        for (open, close) in [("`", "`"), ("\"", "\""), ("“", "”"), ("'", "'")]
        where text.count > 2 && text.hasPrefix(open) && text.hasSuffix(close) {
            // One pair only: marks inside it belong to the text.
            return String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        return text
    }
}
