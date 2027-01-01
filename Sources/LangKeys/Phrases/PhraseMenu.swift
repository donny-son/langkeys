import AppKit

/// The user's saved phrases as a menu: at the text cursor, and inside the menu bar menu.
@MainActor
final class PhraseMenu: NSObject {
    /// A phrase went in.
    var onInserted: (() -> Void)?
    var onEdit: (() -> Void)?

    private let locator = CaretLocator()
    private var isOpening = false

    /// The shortcut: opens the list at the text cursor, or at the pointer when there is none.
    func open() {
        guard !isOpening else { return }
        isOpening = true
        locator.locate { [weak self] place in
            MainActor.assumeIsolated {
                guard let self else { return }
                let point: CGPoint
                switch place {
                case .caret(let rect): point = CGPoint(x: rect.minX, y: rect.minY - 4)
                case .field(let rect) where rect.height < 60: point = CGPoint(x: rect.minX, y: rect.minY - 4)
                case .field, nil: point = NSEvent.mouseLocation
                }
                // Returns when the menu is gone.
                self.make(Preferences.shared.phrases).popUp(positioning: nil, at: point, in: nil)
                self.isOpening = false
            }
        }
    }

    func make(_ phrases: [String]) -> NSMenu {
        let menu = NSMenu(title: "Saved Phrases")
        for (index, phrase) in phrases.enumerated() {
            let item = NSMenuItem(
                title: Self.title(phrase), action: #selector(pick(_:)),
                // 1 to 9 pick one without the arrows.
                keyEquivalent: index < 9 ? String(index + 1) : "")
            item.keyEquivalentModifierMask = []
            item.target = self
            item.representedObject = phrase
            item.toolTip = phrase
            menu.addItem(item)
        }
        if phrases.isEmpty {
            let item = NSMenuItem(title: "No saved phrases yet", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let edit = NSMenuItem(title: "Edit Phrases…", action: #selector(edit), keyEquivalent: "")
        edit.target = self
        menu.addItem(edit)
        return menu
    }

    /// One line that tells the phrases apart.
    static func title(_ phrase: String) -> String {
        let line = phrase.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > 50 ? line.prefix(49) + "…" : line
    }

    @objc private func pick(_ sender: NSMenuItem) {
        guard let phrase = sender.representedObject as? String, AXIsProcessTrusted() else { return }
        // The menu has the keyboard until it is gone.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            MainActor.assumeIsolated {
                TextInserter.insert(phrase)
                self?.onInserted?()
            }
        }
    }

    @objc private func edit() {
        onEdit?()
    }
}
