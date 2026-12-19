import AppKit
import Carbon

/// A selectable keyboard input source (a "language" in the input menu).
struct InputSource: Hashable {
    let id: String
    let name: String
    /// Two-letter language badge, e.g. "EN" / "KO". Used when there is no flag for the language.
    let badge: String
    /// Flag emoji for the source's primary language, e.g. 🇺🇸 / 🇰🇷.
    let flag: String?
    let iconURL: URL?

    /// Name prefixed with the flag, for menu rows.
    var displayName: String {
        flag.map { "\($0) \(name)" } ?? name
    }

    var icon: NSImage? {
        guard let iconURL else { return nil }
        return NSImage(contentsOf: iconURL)
    }
}

enum InputSourceManager {
    /// Every enabled, selectable keyboard input source, in input-menu order.
    static func available() -> [InputSource] {
        let filter =
            [
                kTISPropertyInputSourceCategory! as String: kTISCategoryKeyboardInputSource!,
                kTISPropertyInputSourceIsEnabled! as String: kCFBooleanTrue!,
                kTISPropertyInputSourceIsSelectCapable! as String: kCFBooleanTrue!,
            ] as CFDictionary

        guard let list = TISCreateInputSourceList(filter, false),
            let sources = list.takeRetainedValue() as? [TISInputSource]
        else { return [] }

        return sources.compactMap(describe)
    }

    static func current() -> InputSource? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {
            return nil
        }
        return describe(source)
    }

    /// Selects an input source, working around `TISSelectInputSource` being unreliable for
    /// CJKV input methods: the menu can show the new source while typing stays in the old
    /// one, or the switch is dropped outright.
    static func select(id: String) {
        selectionToken += 1
        settlingID = nil
        guard let target = tisSource(id: id) else { return }
        let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        guard current.flatMap(sourceID) != id else { return }

        TISSelectInputSource(target)

        // The switch only sticks for a CJKV source when the system makes it itself. So step
        // onto a plain layout and fire the system's own "previous input source" shortcut,
        // which lands back on the target through the path that works.
        if isCJKV(target, id: id), let shortcut = previousSourceShortcut(),
            let layout = plainLayout(preferring: current)
        {
            settlingID = id
            TISSelectInputSource(layout)
            post(shortcut)
        }

        // Whichever path was taken, check that it landed and select again if it did not.
        let token = selectionToken
        DispatchQueue.main.asyncAfter(deadline: .now() + settleSeconds) {
            guard token == selectionToken else { return }
            settlingID = nil
            let landed = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
            if landed.flatMap(sourceID) != id { TISSelectInputSource(target) }
        }
    }

    /// True while a CJKV switch is passing through its intermediate layout. Selection
    /// changes seen in this window are not where the switch ends up.
    static var isSettling: Bool {
        guard let settlingID else { return false }
        let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        return current.flatMap(sourceID) != settlingID
    }

    /// Whether switching to this source relies on the system's "Select the previous input
    /// source" shortcut, and that shortcut is turned off. Such a switch can silently miss.
    static func isMissingSystemShortcut(forSourceID id: String) -> Bool {
        guard let source = tisSource(id: id), isCJKV(source, id: id) else { return false }
        return previousSourceShortcut() == nil
    }

    /// Marks the key events this app posts, so the event tap can tell them from the user's.
    static let syntheticEventTag: Int64 = 0x4C4B_4559

    private static var selectionToken = 0
    private static var settlingID: String?
    private static let settleSeconds = 0.3

    private static func tisSource(id: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID! as String: id] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false),
            let sources = list.takeRetainedValue() as? [TISInputSource]
        else { return nil }
        return sources.first
    }

    private static func sourceID(_ source: TISInputSource) -> String? {
        property(source, kTISPropertyInputSourceID) as? String
    }

    private static func isCJKV(_ source: TISInputSource, id: String) -> Bool {
        guard let language = language(of: source, id: id) else { return false }
        return ["ko", "ja", "zh", "vi"].contains { language.hasPrefix($0) }
    }

    private static func isPlainLayout(_ source: TISInputSource) -> Bool {
        (property(source, kTISPropertyInputSourceType) as? String)
            == (kTISTypeKeyboardLayout as String)
    }

    /// A plain keyboard layout to step onto: the current one when it qualifies, so nothing
    /// visibly changes on the way.
    private static func plainLayout(preferring current: TISInputSource?) -> TISInputSource? {
        if let current, isPlainLayout(current) { return current }
        let filter =
            [
                kTISPropertyInputSourceType! as String: kTISTypeKeyboardLayout!,
                kTISPropertyInputSourceIsEnabled! as String: kCFBooleanTrue!,
                kTISPropertyInputSourceIsSelectCapable! as String: kCFBooleanTrue!,
            ] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false),
            let sources = list.takeRetainedValue() as? [TISInputSource]
        else { return nil }
        return sources.first
    }

    /// The system shortcut for "Select the previous input source", or nil when the user has
    /// turned it off in Keyboard Shortcuts.
    private static func previousSourceShortcut() -> (key: CGKeyCode, flags: CGEventFlags)? {
        guard
            let domain = UserDefaults.standard.persistentDomain(
                forName: "com.apple.symbolichotkeys"),
            let hotKeys = domain["AppleSymbolicHotKeys"] as? [String: Any],
            let hotKey = hotKeys["60"] as? [String: Any],
            (hotKey["enabled"] as? NSNumber)?.boolValue == true,
            let value = hotKey["value"] as? [String: Any],
            let parameters = value["parameters"] as? [NSNumber], parameters.count >= 3,
            parameters[1].intValue < 0xFFFF
        else { return nil }
        return (CGKeyCode(parameters[1].intValue), CGEventFlags(rawValue: parameters[2].uint64Value))
    }

    private static func post(_ shortcut: (key: CGKeyCode, flags: CGEventFlags)) {
        let source = CGEventSource(stateID: .hidSystemState)
        for keyDown in [true, false] {
            guard
                let event = CGEvent(
                    keyboardEventSource: source, virtualKey: shortcut.key, keyDown: keyDown)
            else { continue }
            event.flags = shortcut.flags
            event.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            event.post(tap: .cghidEventTap)
        }
    }

    /// Fires whenever the selected keyboard input source changes, from anywhere in the system.
    static func observeSelectionChange(_ handler: @escaping () -> Void) -> NSObjectProtocol {
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { _ in handler() }
    }

    private static func describe(_ source: TISInputSource) -> InputSource? {
        guard let id = property(source, kTISPropertyInputSourceID) as? String else { return nil }
        let name = property(source, kTISPropertyLocalizedName) as? String ?? id
        let iconURL = property(source, kTISPropertyIconImageURL) as? URL
        let language = language(of: source, id: id)
        let badge = (language.map { String($0.prefix(2)) } ?? String(name.prefix(2)))
            .uppercased()
        return InputSource(
            id: id, name: name, badge: badge,
            flag: language.flatMap(FlagLookup.flag(forLanguage:)), iconURL: iconURL)
    }

    /// The language this source types in, or nil when it belongs to no single language.
    ///
    /// `kTISPropertyInputSourceLanguages` is not as tidy as it looks: several Korean and
    /// Chinese layouts report `[""]`, and language-neutral ones like Unicode Hex Input report
    /// every language macOS knows.
    private static func language(of source: TISInputSource, id: String) -> String? {
        let languages = property(source, kTISPropertyInputSourceLanguages) as? [String] ?? []
        // The first entry is the source's own language, and every later entry is just
        // something the layout happens to be able to type — ABC lists twenty of them.
        if let first = languages.first, !first.isEmpty { return first }
        // An empty first entry followed by the whole world means the layout belongs to no
        // language at all (Unicode Hex Input). A short list means macOS simply left the
        // language off a layout that has one, so recover it from the ID.
        if languages.count > languageClaimLimit { return nil }
        return languageByIDKeyword.first { id.localizedCaseInsensitiveContains($0.keyword) }?
            .language
    }

    /// An unlabelled source listing more languages than this belongs to none of them.
    private static let languageClaimLimit = 5

    /// Recovers the language of the layouts that declare none, by the script named in their
    /// source ID. Ordered: "TraditionalPinyin" has to lose to "Traditional".
    private static let languageByIDKeyword: [(keyword: String, language: String)] = [
        ("Hangul", "ko"), ("Korean", "ko"), ("Romaja", "ko"),
        ("Traditional", "zh-Hant"), ("Zhuyin", "zh-Hant"), ("Cangjie", "zh-Hant"),
        ("Pinyin", "zh-Hans"), ("Wubi", "zh-Hans"),
    ]

    private static func property(_ source: TISInputSource, _ key: CFString?) -> Any? {
        guard let key, let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<AnyObject>.fromOpaque(pointer).takeUnretainedValue()
    }
}
