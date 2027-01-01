import AppKit

/// Corrects a misheard word where it stands, and adds it to the dictionary.
@MainActor
final class WordCorrector {
    private struct Target {
        let app: pid_t
        /// Nil when the word came through the clipboard, from an app that does not say what is selected.
        let text: FocusedText?
        let correction: Correction
    }

    private let panel = CorrectionPanel()
    private let locator = CaretLocator()
    private let queue = DispatchQueue(label: "so.dou.langkeys.correct", qos: .userInitiated)
    private var target: Target?
    private var isBusy = false

    init() {
        panel.onSave = { [weak self] in self?.save($0) }
        panel.onCancel = { [weak self] in self?.cancel() }
    }

    /// The shortcut. Pressed again, it closes the field.
    func begin() {
        if panel.isEditing { return cancel() }
        guard !isBusy, AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
            app.processIdentifier != getpid()
        else { return }
        isBusy = true
        Task {
            defer { isBusy = false }
            let pid = app.processIdentifier
            let place = await withCheckedContinuation { done in locator.locate { done.resume(returning: $0) } }
            switch await onQueue({ FocusedText.read(app: pid) }) {
            case .text(let text):
                start(
                    Correction(selected: text.selected, before: text.before), in: text, app: pid, at: place)
            case .unknown:
                // The shortcut's own keys would turn ⌘C into something else.
                guard await Self.keysAreUp(), Self.isInFront(pid) else { return }
                let copied = await TextInserter.copySelection()
                start(Correction(selected: copied, before: nil), in: nil, app: pid, at: place)
            case .password:
                break
            }
        }
    }

    private func start(
        _ correction: Correction?, in text: FocusedText?, app: pid_t, at place: CaretLocator.Place?
    ) {
        guard Self.isInFront(app) else { return }
        // Without a place the word is most likely where the pointer selected it.
        let mouse = NSEvent.mouseLocation
        let place = place ?? .caret(CGRect(x: mouse.x, y: mouse.y, width: 0, height: 16))
        guard let correction else { return panel.show("Select the misheard word first", at: place) }
        target = Target(app: app, text: text, correction: correction)
        panel.edit(correction.heard, at: place)
    }

    private func cancel() {
        target = nil
        panel.close()
    }

    private func save(_ written: String) {
        let written = written.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let target, !written.isEmpty, written != target.correction.heard else { return cancel() }
        cancel()
        let entry = target.correction.entry(writing: written)
            .flatMap { $0.written.count <= LexiconImport.maxWritten ? $0 : nil }
        if let entry { UserDictionary.add([entry]) }

        isBusy = true
        Task {
            defer { isBusy = false }
            let isReplaced = await replace(target, with: written)
            var message = entry.map { "Added \($0.spoken) → \($0.written)" } ?? "Too long for the dictionary"
            if !isReplaced { message += ". The text was not changed" }
            panel.show(message)
        }
    }

    private func replace(_ target: Target, with written: String) async -> Bool {
        let correction = target.correction
        // The keyboard has to be back in the app, and Return up again.
        guard await Self.keysAreUp() else { return false }
        try? await Task.sleep(nanoseconds: 120_000_000)
        guard Self.isInFront(target.app) else { return false }
        if let text = target.text {
            guard text.isEditable, await onQueue({ text.select(correction) }), Self.isInFront(target.app)
            else { return false }
        }
        TextInserter.insert(correction.lead + written + correction.tail)
        return true
    }

    private func onQueue<Value>(_ work: @escaping () -> Value) async -> Value {
        await withCheckedContinuation { done in queue.async { done.resume(returning: work()) } }
    }

    private static func isInFront(_ app: pid_t) -> Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == app
    }

    /// Waits until no modifier is held.
    private static func keysAreUp() async -> Bool {
        let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        for _ in 0..<60 {
            if CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: modifiers) { return true }
            try? await Task.sleep(nanoseconds: 25_000_000)
        }
        return false
    }
}
