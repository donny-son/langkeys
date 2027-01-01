import AppKit
import Carbon

/// A key with ⌘, ⌃ or ⌥ that works in every app.
struct Shortcut: Equatable {
    let keyCode: Int
    /// In Carbon's terms.
    let modifiers: Int

    /// "W" for word. Window managers such as Rectangle leave it free.
    static let correction = Shortcut(keyCode: kVK_ANSI_W, modifiers: controlKey | optionKey)

    static let phrases = Shortcut(keyCode: kVK_ANSI_S, modifiers: controlKey | optionKey)

    init(keyCode: Int, modifiers: Int) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Nil unless it is a character, with ⌘ or ⌃: with ⌥ alone it would take away a letter.
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        var modifiers = 0
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        if flags.contains(.command) { modifiers |= cmdKey }
        self.init(keyCode: Int(event.keyCode), modifiers: modifiers)
        guard modifiers & (controlKey | cmdKey) != 0, letter != nil else { return nil }
    }

    init?(stored: [Int]) {
        guard stored.count == 2 else { return nil }
        self.init(keyCode: stored[0], modifiers: stored[1])
    }

    var stored: [Int] { [keyCode, modifiers] }

    private var letter: Character? {
        guard let character = KeyboardLayout.character(of: CGKeyCode(keyCode)), !character.isWhitespace,
            character.unicodeScalars.allSatisfy({ $0.value > 0x20 && $0.value < 0xF700 && $0.value != 0x7F })
        else { return nil }
        return character
    }

    var title: String {
        let signs = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return signs.filter { modifiers & $0.0 != 0 }.map(\.1).joined()
            + (letter.map { String($0).uppercased() } ?? "?")
    }
}

/// Calls back when the shortcut is pressed in any app, and keeps the key from that app.
final class GlobalShortcut {
    var onPress: (() -> Void)?

    private let id: UInt32
    private var shortcut: Shortcut?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// The ids of two shortcuts have to differ.
    init(id: UInt32) {
        self.id = id
    }

    func set(_ new: Shortcut?) {
        guard new != shortcut else { return }
        shortcut = new
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        guard let new else { return }
        installHandler()
        RegisterEventHotKey(
            UInt32(new.keyCode), UInt32(new.modifiers), EventHotKeyID(signature: 0x4C61_6E67, id: id),
            GetApplicationEventTarget(), 0, &hotKey)
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let shortcut = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
                var pressed = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &pressed)
                // Every shortcut hears of all of them.
                guard pressed.id == shortcut.id else { return OSStatus(eventNotHandledErr) }
                shortcut.onPress?()
                return noErr
            }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}

/// What the keys type, whatever input method is active.
enum KeyboardLayout {
    static func character(of code: CGKeyCode, withCommand: Bool = false) -> Character? {
        guard let layout = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let pointer = TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            guard let table = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            var deadKeys: UInt32 = 0
            var length = 0
            var characters = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(
                table, code, UInt16(kUCKeyActionDown), withCommand ? UInt32(cmdKey >> 8) : 0,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys,
                characters.count, &length, &characters)
            guard status == noErr, length == 1 else { return nil }
            return String(utf16CodeUnits: characters, count: 1).first
        }
    }

    /// The key that types a letter while ⌘ is held. It is not the same key on every layout: Dvorak and
    /// Bépo have it elsewhere.
    static func keyCode(typing letter: Character) -> CGKeyCode {
        let usual: [Character: Int] = ["c": kVK_ANSI_C, "v": kVK_ANSI_V, "z": kVK_ANSI_Z]
        let standard = CGKeyCode(usual[letter] ?? kVK_ANSI_V)
        // The usual key first, so a layout that has the letter twice keeps the ordinary one.
        return ([standard] + (0..<CGKeyCode(128))).first {
            character(of: $0, withCommand: true) == letter
        } ?? standard
    }
}
