import Foundation

/// User-visible configuration: which lone modifier tap selects which input source, and how
/// the notch flag behaves.
final class Preferences: ObservableObject {
    static let shared = Preferences()

    private let defaults = UserDefaults.standard

    /// Called whenever anything changes, for the AppKit side of the app.
    var onChange: (() -> Void)?

    @Published private(set) var mappings: [ModifierKey: String] = [:]
    @Published private(set) var sides: [ModifierKey: NotchSide] = [:]

    /// Key taps switch the input source.
    @Published var isEnabled: Bool {
        didSet { store(isEnabled, "enabled") }
    }

    /// Holding a mapped key dictates in its language. Off until the user downloads the model.
    @Published var isDictationEnabled: Bool {
        didSet { store(isDictationEnabled, "dictationEnabled") }
    }

    /// How long a key has to be down before it dictates. Long enough that a tap, or the first
    /// half of a shortcut, rarely gets there.
    @Published var holdSeconds: Double {
        didSet { store(holdSeconds, "holdSeconds") }
    }

    /// A dictation keeps the full stop it ends with.
    @Published var endsWithFullStop: Bool {
        didSet { store(endsWithFullStop, "endWithFullStop") }
    }

    /// "Um" and repeated words are written down too.
    @Published var keepsFillerWords: Bool {
        didSet { store(keepsFillerWords, "keepFillerWords") }
    }

    /// The bubble offers to take a dictation back.
    @Published var offersUndo: Bool {
        didSet { store(offersUndo, "offerUndo") }
    }

    /// Keys whose dictations may mix in the languages of the other mapped keys.
    @Published var mixedKeys: Set<ModifierKey> {
        didSet { store(mixedKeys.map { String($0.rawValue) }.sorted(), "mixedKeys") }
    }

    /// The user's own words.
    @Published var dictionary: [LexiconEntry] {
        didSet {
            if let data = try? JSONEncoder().encode(dictionary) { store(data, "dictionary") }
        }
    }

    /// Built-in words that are turned off, by `LexiconPreset.id`.
    @Published var disabledWords: Set<String> {
        didSet { store(disabledWords.sorted(), "disabledWords") }
    }

    /// "Heart emoji" is written as one.
    @Published var writesEmoji: Bool {
        didSet { store(writesEmoji, "writeEmoji") }
    }

    /// Corrects the selected word. Nil when turned off.
    @Published var correctionShortcut: Shortcut? {
        didSet { store(correctionShortcut?.stored ?? [], "correctionShortcut") }
    }

    /// Text the user writes often, in the order of the list.
    @Published var phrases: [String] {
        didSet { store(phrases, "phrases") }
    }

    /// Opens the list of phrases. Nil when turned off.
    @Published var phrasesShortcut: Shortcut? {
        didSet { store(phrasesShortcut?.stored ?? [], "phrasesShortcut") }
    }

    /// A flag animates out of the notch on every switch.
    @Published var showsNotchHUD: Bool {
        didSet { store(showsNotchHUD, "showNotchHUD") }
    }

    /// The notch grows into a small panel when the pointer comes to it.
    @Published var opensNotchOnHover: Bool {
        didSet { store(opensNotchOnHover, "openNotchOnHover") }
    }

    /// A bubble at the text cursor shows switches and dictations.
    @Published var showsCaretBubble: Bool {
        didSet { store(showsCaretBubble, "showCaretBubble") }
    }

    /// The bubble also shows the words while they are being spoken.
    @Published var showsLiveText: Bool {
        didSet { store(showsLiveText, "showLiveText") }
    }

    /// The flag stays out so the current input mode is always visible. When false it tucks
    /// back in after `flagDwellSeconds`.
    @Published var flagStaysVisible: Bool {
        didSet { store(flagStaysVisible, "flagStaysVisible") }
    }

    @Published var flagDwellSeconds: Double {
        didSet { store(flagDwellSeconds, "flagDwellSeconds") }
    }

    /// The menu bar item. With it hidden, the settings window is reachable by launching the
    /// app again from Spotlight or Finder.
    @Published var showsMenuBarIcon: Bool {
        didSet { store(showsMenuBarIcon, "showMenuBarIcon") }
    }

    /// A daily check against the GitHub releases feed. Only prompts when there is something
    /// newer than the running version.
    @Published var checksForUpdates: Bool {
        didSet { store(checksForUpdates, "checkForUpdates") }
    }

    /// When the last check actually reached GitHub, so a relaunch does not mean another one.
    @Published var lastUpdateCheck: Date? {
        didSet { defaults.set(lastUpdateCheck, forKey: "lastUpdateCheck") }
    }

    /// A version the user chose to sit out. Manual checks ignore it.
    @Published var skippedUpdateVersion: String? {
        didSet { defaults.set(skippedUpdateVersion, forKey: "skippedUpdateVersion") }
    }

    private init() {
        AppBuild.copyReleaseSettings(to: defaults)
        isEnabled = defaults.object(forKey: "enabled") as? Bool ?? true
        isDictationEnabled = defaults.bool(forKey: "dictationEnabled")
        holdSeconds = defaults.object(forKey: "holdSeconds") as? Double ?? 0.4
        endsWithFullStop = defaults.object(forKey: "endWithFullStop") as? Bool ?? true
        keepsFillerWords = defaults.bool(forKey: "keepFillerWords")
        offersUndo = defaults.object(forKey: "offerUndo") as? Bool ?? true
        mixedKeys = Set(
            (defaults.stringArray(forKey: "mixedKeys") ?? [])
                .compactMap { Int64($0).flatMap(ModifierKey.init(rawValue:)) })
        dictionary =
            defaults.data(forKey: "dictionary")
            .flatMap { try? JSONDecoder().decode([LexiconEntry].self, from: $0) } ?? []
        disabledWords = Set(defaults.stringArray(forKey: "disabledWords") ?? [])
        writesEmoji = defaults.object(forKey: "writeEmoji") as? Bool ?? true
        correctionShortcut =
            (defaults.array(forKey: "correctionShortcut") as? [Int]).map(Shortcut.init(stored:))
            ?? .correction
        phrases = defaults.stringArray(forKey: "phrases") ?? []
        phrasesShortcut =
            (defaults.array(forKey: "phrasesShortcut") as? [Int]).map(Shortcut.init(stored:)) ?? .phrases
        showsNotchHUD = defaults.object(forKey: "showNotchHUD") as? Bool ?? true
        opensNotchOnHover = defaults.object(forKey: "openNotchOnHover") as? Bool ?? true
        showsCaretBubble = defaults.object(forKey: "showCaretBubble") as? Bool ?? true
        showsLiveText = defaults.object(forKey: "showLiveText") as? Bool ?? true
        flagStaysVisible = defaults.object(forKey: "flagStaysVisible") as? Bool ?? true
        flagDwellSeconds = defaults.object(forKey: "flagDwellSeconds") as? Double ?? 1.3
        showsMenuBarIcon = defaults.object(forKey: "showMenuBarIcon") as? Bool ?? true
        checksForUpdates = defaults.object(forKey: "checkForUpdates") as? Bool ?? true
        lastUpdateCheck = defaults.object(forKey: "lastUpdateCheck") as? Date
        skippedUpdateVersion = defaults.string(forKey: "skippedUpdateVersion")

        let storedMappings = defaults.dictionary(forKey: "mappings") as? [String: String] ?? [:]
        for (rawKey, sourceID) in storedMappings {
            guard let code = Int64(rawKey), let key = ModifierKey(rawValue: code) else { continue }
            mappings[key] = sourceID
        }
        let storedSides = defaults.dictionary(forKey: "notchSides") as? [String: String] ?? [:]
        for (rawKey, rawSide) in storedSides {
            guard let code = Int64(rawKey), let key = ModifierKey(rawValue: code),
                let side = NotchSide(rawValue: rawSide)
            else { continue }
            sides[key] = side
        }

        if storedMappings.isEmpty && !defaults.bool(forKey: "didSeedDefaults") {
            seedDefaults()
        }
    }

    // MARK: - Mappings

    func inputSourceID(for key: ModifierKey) -> String? {
        mappings[key]
    }

    func setInputSource(_ sourceID: String?, for key: ModifierKey) {
        mappings[key] = sourceID
        persistMappings()
        onChange?()
    }

    /// Which side of the notch this key's flag slides out from.
    func notchSide(for key: ModifierKey) -> NotchSide {
        sides[key] ?? key.defaultNotchSide
    }

    func setNotchSide(_ side: NotchSide, for key: ModifierKey) {
        sides[key] = side
        persistMappings()
        onChange?()
    }

    /// The side to use for a switch that did not come from a mapped key — the input menu,
    /// another app, or launch.
    func notchSide(forSourceID sourceID: String) -> NotchSide {
        guard let key = ModifierKey.allCases.first(where: { mappings[$0] == sourceID }) else {
            return .left
        }
        return notchSide(for: key)
    }

    // MARK: - Persistence

    private func store(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }

    private func persistMappings() {
        defaults.set(
            Dictionary(uniqueKeysWithValues: mappings.map { (String($0.key.rawValue), $0.value) }),
            forKey: "mappings")
        defaults.set(
            Dictionary(
                uniqueKeysWithValues: sides.map { (String($0.key.rawValue), $0.value.rawValue) }),
            forKey: "notchSides")
    }

    /// First launch: map the right-hand ⌘/⌥ to the first two available input sources,
    /// so the app does something useful before the user opens the menu.
    private func seedDefaults() {
        defaults.set(true, forKey: "didSeedDefaults")
        let sources = InputSourceManager.available()
        guard sources.count >= 2 else { return }
        mappings[.rightCommand] = sources[0].id
        mappings[.rightOption] = sources[1].id
        persistMappings()
    }
}
