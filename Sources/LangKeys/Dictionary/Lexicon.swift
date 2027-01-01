import Foundation

/// One line of the user's dictionary: said like this, written like that.
struct LexiconEntry: Codable, Hashable, Identifiable {
    var id = UUID()
    var spoken: String
    var written: String
}

extension [LexiconEntry] {
    /// With a line added. There is one for each way of saying it: the new one takes the
    /// old one's place.
    func saying(_ spoken: String, writes written: String) -> [LexiconEntry] {
        filter { $0.spoken.caseInsensitiveCompare(spoken) != .orderedSame } + [LexiconEntry(spoken: spoken, written: written)]
    }
}

/// A line the app brings along for a language. The user can turn it off.
struct LexiconPreset: Identifiable {
    let language: Language
    /// The ways to say it; the first is the one shown.
    let spoken: [String]
    let written: String
    /// `nil`: worked out from what is written.
    var joining: Lexicon.Joining?

    var id: String { "\(language.code):\(spoken[0])" }

    init(_ language: Language, _ spoken: [String], _ written: String, _ joining: Lexicon.Joining? = nil) {
        self.language = language
        self.spoken = spoken
        self.written = written
        self.joining = joining
    }
}

/// The dictionary: words of a transcript that are written as something else ("느낌표" as
/// "!", "크크" as "ㅋㅋ", "쿠버네티스" as "Kubernetes"). Applied to what the speech model
/// wrote, in the app and in the keyboard; it runs no model and needs no memory to speak of.
///
/// Only whole words are replaced: "느낌표를 붙여" stays as it is. A word of the user's own
/// keeps a Korean particle ("쿠버네티스를" becomes "Kubernetes를").
struct Lexicon {
    /// How what is written sits between its neighbours.
    enum Joining {
        /// A word: a space on both sides.
        case word
        /// Spaced like a word, but a Korean particle means the command is being discussed.
        case emoji
        /// "(": nothing between it and the next word.
        case open
        /// "!" or ")": nothing between it and the word before.
        case close
        /// "@" or a new line: nothing on either side.
        case both
        /// A straight quotation mark: opens, then closes, in turns.
        case quote
    }

    private struct Rule {
        var written: String
        var joining: Joining
    }

    private struct Match {
        var rule: Rule
        var span: Int
        var particle = ""
        var tail = ""
    }

    /// By the words as said, lower case and without accents, one space between them.
    private var exact: [String: Rule] = [:]
    /// Korean ones again without their spaces: the model writes "괄호 열고" or "괄호열고",
    /// "크크크" or "크 크 크".
    private var loose: [String: Rule] = [:]
    /// The most words of a transcript one line can take up.
    private var maxSpan = 1
    /// Their voice emoji (`EmojiCatalog`) are looked up where they are, not copied here.
    private let languages: [Language]
    private let writesEmoji: Bool
    /// Voice emoji that are turned off or rewritten, by `LexiconPreset.id`.
    private var emojiOff: Set<String> = []

    /// `changed`: lines of the app the user rewrote, by `LexiconPreset.id`. Such a line is
    /// said the user's way only.
    init(
        languages: [Language], entries: [LexiconEntry] = [], disabled: Set<String> = [],
        changed: [String: LexiconEntry] = [:], writesEmoji: Bool = true
    ) {
        self.languages = languages
        self.writesEmoji = writesEmoji
        emojiOff = disabled
        if !languages.isEmpty { maxSpan = EmojiCatalog.maxWords }
        for preset in languages.flatMap(Self.wordPresets) where !disabled.contains(preset.id) {
            if let mine = changed[preset.id] {
                add(mine.spoken, mine.written, mine.written == preset.written ? preset.joining : nil)
            } else {
                for spoken in preset.spoken { add(spoken, preset.written, preset.joining) }
            }
        }
        // A voice emoji the user rewrote is said their way only.
        for (id, mine) in changed where !disabled.contains(id) {
            guard let language = languages.first(where: { id.hasPrefix($0.code + ":") }),
                  let preset = EmojiCatalog.table(for: language).preset(id: id) else { continue }
            emojiOff.insert(id)
            add(mine.spoken, mine.written, mine.written == preset.written ? .emoji : nil)
        }
        // The user's own lines come last and win.
        for entry in entries { add(entry.spoken, entry.written, nil) }
    }

    var isEmpty: Bool { exact.isEmpty && languages.isEmpty }

    private mutating func add(_ spoken: String, _ written: String, _ joining: Joining?) {
        let words = Self.normalize(spoken).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty, !written.isEmpty else { return }
        let rule = Rule(written: written, joining: joining ?? Self.joining(for: written))
        exact[words.joined(separator: " ")] = rule
        var span = words.count
        let joined = words.joined()
        if joined.unicodeScalars.contains(where: Self.isHangul) {
            loose[joined] = rule
            span = joined.count
        }
        maxSpan = max(maxSpan, min(span, EmojiCatalog.maxWords))
    }

    // MARK: - Applying

    /// `text` has single spaces between its words (`TextCleanup.tidy`).
    func apply(_ text: String) -> String {
        guard !isEmpty else { return text }
        let tokens = text.split(separator: " ").map(String.init)
        var out = ""
        /// No space before the next piece.
        var glued = true
        var quoteOpen = false
        var index = 0
        while index < tokens.count {
            guard let match = match(tokens, at: index) else {
                if !glued { out += " " }
                let token = tokens[index]
                if let stop = token.last, ".。".contains(stop), Self.endsInEmoji(token.dropLast().last) {
                    out += token.dropLast()
                } else {
                    out += token
                }
                glued = false
                index += 1
                continue
            }
            index += match.span
            let written = match.rule.written
            var joining = match.rule.joining
            if joining == .quote {
                joining = quoteOpen ? .close : .open
                quoteOpen.toggle()
            }
            switch joining {
            case .word, .emoji:
                if !glued { out += " " }
                out += written + match.particle
                // Only discard a model-supplied stop. A spoken punctuation command
                // is a separate rule, and punctuation in custom text is literal.
                if match.particle.isEmpty && (joining == .emoji || Self.endsInEmoji(written.last)) {
                    if match.tail.isEmpty, index < tokens.count, [".", "。"].contains(tokens[index]) {
                        index += 1
                    } else if match.tail != "." && match.tail != "。" {
                        out += match.tail
                    }
                } else {
                    out += match.tail
                }
                glued = false
            case .open:
                if !glued { out += " " }
                out += written
                glued = true
            case .close:
                // "좋아요. 느낌표." is "좋아요!": the model's own full stops give way to a
                // mark that ends the sentence. After ")" or "%" its full stop stays.
                let ends = written.first { !$0.isWhitespace }.map { "!?.,…！？。，、؟،".contains($0) } ?? false
                if ends {
                    if let last = out.last, ".,。".contains(last), !out.hasSuffix("..") { out.removeLast() }
                    out += written
                } else {
                    out += written + match.tail
                }
                glued = false
            case .both, .quote:
                out += written
                glued = true
            }
        }
        return out
    }

    private static func endsInEmoji(_ character: Character?) -> Bool {
        guard let character else { return false }
        // ASCII digits, # and * have the Emoji property even without a keycap.
        return character.unicodeScalars.contains { $0.value == 0x20E3 || (!$0.isASCII && $0.properties.isEmoji) }
    }

    /// The longest run of words from `index` on that is a line of the dictionary.
    private func match(_ tokens: [String], at index: Int) -> Match? {
        for span in stride(from: min(maxSpan, tokens.count - index), through: 1, by: -1) {
            var words = tokens[index..<index + span].map { $0 }
            // What the model put behind the last word ("느낌표.") is not part of it.
            var tail = ""
            while let last = words[span - 1].last, Self.trailing.contains(last) {
                tail.insert(words[span - 1].removeLast(), at: tail.startIndex)
            }
            words = words.map(Self.normalize)
            guard !words[span - 1].isEmpty else { continue }
            if let rule = rule(for: words) { return Match(rule: rule, span: span, tail: tail) }
            // "쿠버네티스를", "deployment가": a word with a particle, not a mark.
            let last = words[span - 1]
            for particle in Self.particles where last.count > particle.count && last.hasSuffix(particle) {
                words[span - 1] = String(last.dropLast(particle.count))
                if let rule = rule(for: words), rule.joining == .word {
                    return Match(rule: rule, span: span, particle: particle, tail: tail)
                }
            }
        }
        return nil
    }

    private func rule(for words: [String]) -> Rule? {
        if let rule = exact[words.joined(separator: " ")] ?? loose[words.joined()] { return rule }
        for language in languages where writesEmoji {
            let table = EmojiCatalog.table(for: language)
            if let index = table.index(of: words), !emojiOff.contains(table.presets[index].id) {
                return Rule(written: table.lines[index].symbol, joining: .emoji)
            }
        }
        return nil
    }

    // MARK: - Letters and marks

    private static let trailing = Set(".,!?…。;:！？、，؟،")
    private static let closers = Set("!?.,;:！？。、，؟،)]}>%~…\u{202F}\u{00A0}")
    private static let openers = Set("([{<¿¡")
    private static let joiners = Set("@/_")

    /// Longest first, so "에서" is not taken for "서" behind an "에".
    static let particles = [
        "에서는", "으로는", "입니다", "이에요", "에서", "에게", "으로", "이랑", "까지", "부터", "처럼", "보다", "한테",
        "에는", "에도", "이나", "예요", "은", "는", "이", "가", "을", "를", "에", "의", "로", "도", "만", "와", "과", "랑",
    ]

    static func isHangul(_ scalar: Unicode.Scalar) -> Bool {
        (0xAC00...0xD7AF).contains(scalar.value) || (0x3130...0x318F).contains(scalar.value)
    }

    /// Lower case, without accents, composed: "Signo de exclamación" is "signo de exclamacion".
    static func normalize(_ text: String) -> String {
        text.replacingOccurrences(of: "’", with: "'")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .precomposedStringWithCanonicalMapping
    }

    static func joining(for written: String) -> Joining {
        if written.allSatisfy(\.isWhitespace) { return .both }
        if written == "\"" { return .quote }
        if written.allSatisfy(joiners.contains) { return .both }
        if written.allSatisfy(openers.contains) { return .open }
        if written.allSatisfy(closers.contains) { return .close }
        return .word
    }

    /// Dictated text that starts with this follows what is in the field without a space.
    static func joinsToPrevious(_ character: Character) -> Bool {
        closers.contains(character) || joiners.contains(character) || character.isNewline
    }

    /// Dictated text follows this in the field without a space.
    static func joinsToNext(_ character: Character) -> Bool {
        openers.contains(character) || joiners.contains(character) || character.isWhitespace
    }

    /// What is written, for a list: a new line would not show.
    static func display(_ written: String) -> String {
        written == "\n" ? "↵" : written.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - What the app brings along

    static func wordPresets(for language: Language) -> [LexiconPreset] {
        func line(_ spoken: String..., to written: String, _ joining: Joining? = nil) -> LexiconPreset {
            LexiconPreset(language, spoken, written, joining)
        }
        switch language {
        case .korean:
            return [
                line("느낌표", to: "!"),
                line("물음표", to: "?"),
                line("마침표", to: "."),
                line("쉼표", to: ","),
                line("쩜쩜쩜", "점점점", to: "..."),
                // Not "점점": that is a word.
                line("쩜쩜", to: ".."),
                line("크크", to: "ㅋㅋ"),
                line("크크크", to: "ㅋㅋㅋ"),
                line("하하", to: "ㅎㅎ"),
                line("하하하", to: "ㅎㅎㅎ"),
                line("괄호 열고", to: "("),
                line("괄호 닫고", to: ")"),
                line("대괄호 열고", to: "["),
                line("대괄호 닫고", to: "]"),
                line("꺽새 열고", "꺾쇠 열고", "꺽쇠 열고", "꺾새 열고", to: "<"),
                line("꺽새 닫고", "꺾쇠 닫고", "꺽쇠 닫고", "꺾새 닫고", to: ">"),
                line("퍼센트", to: "%"),
                line("따옴표", to: "\""),
                line("골뱅이", to: "@"),
                line("물결", "물결표", to: "~"),
                line("줄 바꿈", to: "\n"),
            ]
        case .english:
            return [
                line("exclamation mark", "exclamation point", to: "!"),
                line("question mark", to: "?"),
                line("comma", to: ","),
                line("full stop", to: "."),
                line("dot dot dot", "ellipsis", to: "..."),
                line("open parenthesis", "open paren", to: "("),
                line("close parenthesis", "close paren", to: ")"),
                line("open bracket", to: "["),
                line("close bracket", to: "]"),
                line("open angle bracket", to: "<"),
                line("close angle bracket", to: ">"),
                line("percent sign", to: "%"),
                line("open quote", to: "\"", .open),
                line("close quote", to: "\"", .close),
                line("at sign", to: "@"),
                line("tilde", to: "~"),
                line("new line", "newline", to: "\n"),
            ]
        case .spanish:
            return [
                line("signo de exclamación", to: "!"),
                line("signo de interrogación", to: "?"),
                line("coma", to: ","),
                line("puntos suspensivos", to: "..."),
                line("abrir paréntesis", to: "("),
                line("cerrar paréntesis", to: ")"),
                line("arroba", to: "@"),
                line("nueva línea", to: "\n"),
            ]
        case .french:
            // French sets a narrow space before "!" and "?".
            return [
                line("point d'exclamation", to: "\u{202F}!"),
                line("point d'interrogation", to: "\u{202F}?"),
                line("virgule", to: ","),
                line("points de suspension", to: "..."),
                line("ouvrir la parenthèse", to: "("),
                line("fermer la parenthèse", to: ")"),
                line("arobase", to: "@"),
                line("nouvelle ligne", "à la ligne", to: "\n"),
            ]
        case .german:
            return [
                line("Ausrufezeichen", to: "!"),
                line("Fragezeichen", to: "?"),
                line("Komma", to: ","),
                line("Punkt Punkt Punkt", to: "..."),
                line("Klammer auf", to: "("),
                line("Klammer zu", to: ")"),
                line("At-Zeichen", to: "@"),
                line("neue Zeile", to: "\n"),
            ]
        case .italian:
            return [
                line("punto esclamativo", to: "!"),
                line("punto interrogativo", to: "?"),
                line("virgola", to: ","),
                line("puntini di sospensione", to: "..."),
                line("apri parentesi", to: "("),
                line("chiudi parentesi", to: ")"),
                line("chiocciola", to: "@"),
                line("nuova riga", "a capo", to: "\n"),
            ]
        case .portuguese:
            return [
                line("ponto de exclamação", to: "!"),
                line("ponto de interrogação", to: "?"),
                line("vírgula", to: ","),
                line("reticências", to: "..."),
                line("abrir parênteses", to: "("),
                line("fechar parênteses", to: ")"),
                line("arroba", to: "@"),
                line("nova linha", to: "\n"),
            ]
        case .arabic:
            return [
                line("علامة تعجب", to: "!"),
                line("علامة استفهام", to: "؟"),
                line("نقطة", to: "."),
                line("فاصلة", to: "،"),
                line("سطر جديد", to: "\n"),
            ]
        case .greek:
            return [
                line("θαυμαστικό", to: "!"),
                line("ερωτηματικό", to: ";"),
                line("τελεία", to: "."),
                line("κόμμα", to: ","),
                line("νέα γραμμή", to: "\n"),
            ]
        case .polish:
            return [
                line("wykrzyknik", to: "!"),
                line("znak zapytania", to: "?"),
                line("kropka", to: "."),
                line("przecinek", to: ","),
                line("nowa linia", to: "\n"),
            ]
        case .vietnamese:
            return [
                line("dấu chấm than", to: "!"),
                line("dấu hỏi", to: "?"),
                line("dấu chấm", to: "."),
                line("dấu phẩy", to: ","),
                line("xuống dòng", to: "\n"),
            ]
        case .japanese:
            return [
                line("感嘆符", to: "！"),
                line("疑問符", to: "？"),
                line("句点", to: "。"),
                line("読点", to: "、"),
                line("改行", to: "\n"),
            ]
        case .chinese:
            return [
                line("感叹号", to: "！"),
                line("问号", to: "？"),
                line("句号", to: "。"),
                line("逗号", to: "，"),
                line("换行", to: "\n"),
            ]
        case .dutch:
            return [
                line("uitroepteken", to: "!"),
                line("vraagteken", to: "?"),
                line("komma", to: ","),
                line("puntje puntje puntje", to: "..."),
                line("haakje openen", to: "("),
                line("haakje sluiten", to: ")"),
                line("apenstaartje", to: "@"),
                line("nieuwe regel", to: "\n"),
            ]
        }
    }
}
