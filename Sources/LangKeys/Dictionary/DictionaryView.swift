import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The Dictionary tab of the settings.
struct DictionaryView: View {
    @ObservedObject var prefs = Preferences.shared

    @State private var spoken = ""
    @State private var written = ""
    /// The line being changed. Nil while the fields are for a new one.
    @State private var editing: LexiconEntry?
    @State private var message: String?
    @State private var showsBuiltIn = false
    @FocusState private var isSpokenFocused: Bool

    private var newEntry: LexiconEntry? {
        let spoken = spoken.trimmingCharacters(in: .whitespaces)
        let written = written.trimmingCharacters(in: .whitespaces)
        // The limits of an import, so that a dictionary can always be moved.
        guard (1...LexiconImport.maxSpoken).contains(spoken.count),
            (1...LexiconImport.maxWritten).contains(written.count)
        else { return nil }
        return LexiconEntry(spoken: spoken, written: written)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(
                    "Words that dictation should write differently, such as 쿠버네티스 as Kubernetes. "
                        + "Only whole words are replaced, and a Korean particle stays: 쿠버네티스를 becomes "
                        + "Kubernetes를."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                fields
                CorrectionShortcutRow()
                words

                Divider()

                Toggle("Write emoji by name, such as \u{201C}heart emoji\u{201D} or \u{201C}하트 이모지\u{201D}", isOn: $prefs.writesEmoji)
                builtIn
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - The user's own words

    private var fields: some View {
        HStack(spacing: 8) {
            TextField("Heard as", text: $spoken)
                .focused($isSpokenFocused)
                .onSubmit(save)
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            TextField("Written as", text: $written)
                .onSubmit(save)
            Button(editing == nil ? "Add" : "Save", action: save)
                .disabled(newEntry == nil)
            if editing != nil { Button("Cancel", action: clear) }
        }
        .textFieldStyle(.roundedBorder)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Your words").font(.headline)
                Text("\(prefs.dictionary.count)").foregroundStyle(.secondary)
                Spacer()
                importMenu
            }
            if let message {
                Text(message).font(.callout).foregroundStyle(.secondary)
            }
            // The newest on top, where adding one shows.
            LazyVStack(spacing: 0) {
                ForEach(prefs.dictionary.reversed()) { entry in
                    HStack(spacing: 8) {
                        Text(entry.spoken).frame(maxWidth: .infinity, alignment: .leading)
                        Text(Lexicon.display(entry.written))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button { edit(entry) } label: { Image(systemName: "pencil") }
                            .help("Change")
                            .accessibilityLabel("Change \(entry.spoken)")
                        Button { remove(entry) } label: { Image(systemName: "trash") }
                            .help("Delete")
                            .accessibilityLabel("Delete \(entry.spoken)")
                    }
                    .buttonStyle(.borderless)
                    .lineLimit(1)
                    .padding(.vertical, 5)
                    Divider()
                }
            }
        }
    }

    private func save() {
        guard let entry = newEntry else { return }
        let others = prefs.dictionary.filter { $0.id != editing?.id }
        prefs.dictionary = others.saying(entry.spoken, writes: entry.written)
        clear()
        isSpokenFocused = true
    }

    private func edit(_ entry: LexiconEntry) {
        editing = entry
        spoken = entry.spoken
        written = entry.written
        isSpokenFocused = true
    }

    private func remove(_ entry: LexiconEntry) {
        if editing?.id == entry.id { clear() }
        prefs.dictionary.removeAll { $0.id == entry.id }
    }

    private func clear() {
        editing = nil
        spoken = ""
        written = ""
        message = nil
    }

    // MARK: - Moving words

    private var importMenu: some View {
        Menu("Import & Export") {
            Button("Add Words from Clipboard") {
                add(from: NSPasteboard.general.string(forType: .string) ?? "")
            }
            Button("Add Words from File…", action: openFile)
            Divider()
            Button("Copy All Words") {
                copy(LexiconImport.lines(prefs.dictionary))
                message = "Copied. Paste it into Bilingual on your phone, or on another Mac."
            }
            .disabled(prefs.dictionary.isEmpty)
            Button("Save Words to File…", action: saveFile)
                .disabled(prefs.dictionary.isEmpty)
            Divider()
            Button("Copy a Prompt for Your AI Assistant") {
                copy(LexiconImport.prompt(for: UserDictionary.languages()))
                message = "Paste it into your assistant, copy the answer, and choose Add Words from Clipboard."
            }
        }
        .fixedSize()
    }

    private func add(from text: String) {
        let new = LexiconImport.parse(text)
        guard !new.isEmpty else {
            message = "No words found. Each line has to look like: 쿠버네티스 -> Kubernetes"
            return
        }
        clear()
        let before = prefs.dictionary.count
        UserDictionary.add(new)
        let added = prefs.dictionary.count - before
        let replaced = new.count - added
        message = "Added \(added)" + (replaced > 0 ? ", replaced \(replaced)." : ".")
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            add(from: try String(contentsOf: url, encoding: .utf8))
        } catch {
            message = error.localizedDescription
        }
    }

    private func saveFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "LangKeys Dictionary.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try LexiconImport.lines(prefs.dictionary).write(to: url, atomically: true, encoding: .utf8)
            message = "Saved."
        } catch {
            message = error.localizedDescription
        }
    }

    // MARK: - Built in

    private var builtIn: some View {
        DisclosureGroup("Built-in words", isExpanded: $showsBuiltIn) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(UserDictionary.languages()) { language in
                    Text(language.name).font(.headline).padding(.top, 8)
                    ForEach(Lexicon.wordPresets(for: language)) { preset in
                        Toggle(isOn: binding(for: preset)) {
                            HStack {
                                Text(preset.spoken[0]).frame(width: 190, alignment: .leading)
                                Text(Lexicon.display(preset.written))
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func binding(for preset: LexiconPreset) -> Binding<Bool> {
        Binding(
            get: { !prefs.disabledWords.contains(preset.id) },
            set: { isOn in
                if isOn {
                    prefs.disabledWords.remove(preset.id)
                } else {
                    prefs.disabledWords.insert(preset.id)
                }
            })
    }
}

/// The shortcut that corrects a word in any app.
private struct CorrectionShortcutRow: View {
    @ObservedObject var prefs = Preferences.shared
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Correct a word in any app")
                Spacer()
                Button(monitor != nil ? "Press a shortcut…" : prefs.correctionShortcut?.title ?? "Off") {
                    monitor == nil ? record() : stop()
                }
                if prefs.correctionShortcut != nil, monitor == nil {
                    Button { prefs.correctionShortcut = nil } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless)
                        .help("Turn off")
                        .accessibilityLabel("Turn off the shortcut")
                }
            }
            Text("Select the misheard word, press this, and write it correctly. It is replaced and added here.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDisappear(perform: stop)
    }

    private func record() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stop()
            } else if let shortcut = Shortcut(event: event) {
                prefs.correctionShortcut = shortcut
                stop()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
