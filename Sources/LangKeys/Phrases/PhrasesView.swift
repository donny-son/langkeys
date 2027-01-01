import SwiftUI

/// The Phrases tab of the settings.
struct PhrasesView: View {
    private struct Phrase: Identifiable, Equatable {
        let id = UUID()
        var text: String
    }

    @ObservedObject var prefs = Preferences.shared
    @State private var phrases = Preferences.shared.phrases.map { Phrase(text: $0) }
    @State private var new = ""

    private var trimmed: String { new.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(
                    "Text you write often: an address, an email, a reply. Press the shortcut in any app and "
                        + "pick one with the arrows or its number."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Text("Open the list")
                    Spacer()
                    ShortcutButton(shortcut: $prefs.phrasesShortcut, taken: prefs.correctionShortcut)
                }

                HStack(alignment: .top, spacing: 8) {
                    TextField("New phrase", text: $new, axis: .vertical)
                        .modifier(GrowingField())
                        .onSubmit(add)
                    Button("Add", action: add).disabled(trimmed.isEmpty)
                }

                VStack(spacing: 6) {
                    ForEach($phrases) { $phrase in
                        row($phrase)
                    }
                }
                Text("⌥Return starts a new line.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: phrases) { value in
            prefs.phrases = value.map(\.text).filter {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }
    }

    private func row(_ phrase: Binding<Phrase>) -> some View {
        let index = phrases.firstIndex { $0.id == phrase.wrappedValue.id } ?? 0
        return HStack(alignment: .top, spacing: 8) {
            Text("\(index + 1)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 20, alignment: .trailing)
            TextField("Phrase", text: phrase.text, axis: .vertical)
                .modifier(GrowingField())
            Button { move(index, by: -1) } label: { Image(systemName: "arrow.up") }
                .disabled(index == 0)
                .help("Move up")
                .accessibilityLabel("Move phrase \(index + 1) up")
            Button { move(index, by: 1) } label: { Image(systemName: "arrow.down") }
                .disabled(index >= phrases.count - 1)
                .help("Move down")
                .accessibilityLabel("Move phrase \(index + 1) down")
            Button { phrases.removeAll { $0.id == phrase.wrappedValue.id } } label: { Image(systemName: "trash") }
                .help("Delete")
                .accessibilityLabel("Delete phrase \(index + 1)")
        }
        .buttonStyle(.borderless)
    }

    private func add() {
        guard !trimmed.isEmpty else { return }
        phrases.append(Phrase(text: trimmed))
        new = ""
    }

    private func move(_ index: Int, by step: Int) {
        guard phrases.indices.contains(index), phrases.indices.contains(index + step) else { return }
        phrases.swapAt(index, index + step)
    }
}

/// The system's bordered field stays one line high, whatever is in it.
private struct GrowingField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .lineLimit(1...5)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor)))
    }
}
