import SwiftUI

/// Which tab is open, so that a menu can open a certain one.
final class SettingsTab: ObservableObject {
    enum Tab { case keys, dictation, dictionary, phrases, indicator, general }
    static let shared = SettingsTab()
    @Published var selected = Tab.keys
}

struct SettingsView: View {
    @ObservedObject var tab = SettingsTab.shared
    @ObservedObject var prefs = Preferences.shared
    @ObservedObject var updater = Updater.shared
    @ObservedObject var dictation = Dictation.shared
    @State private var sources: [InputSource] = InputSourceManager.available()
    @State private var isAccessibilityTrusted = AXIsProcessTrusted()

    var onOpenAccessibilitySettings: () -> Void = {}
    var onQuit: () -> Void = {}

    private let permissionTick = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            if !isAccessibilityTrusted {
                permissionBanner
                    .padding([.horizontal, .top], 14)
            }

            TabView(selection: $tab.selected) {
                keysTab
                    .tabItem { Label("Keys", systemImage: "keyboard") }
                    .tag(SettingsTab.Tab.keys)
                dictationTab
                    .tabItem { Label("Dictation", systemImage: "mic") }
                    .tag(SettingsTab.Tab.dictation)
                DictionaryView()
                    .tabItem { Label("Dictionary", systemImage: "character.book.closed") }
                    .tag(SettingsTab.Tab.dictionary)
                PhrasesView()
                    .tabItem { Label("Phrases", systemImage: "text.quote") }
                    .tag(SettingsTab.Tab.phrases)
                indicatorTab
                    .tabItem { Label("Indicator", systemImage: "rectangle.topthird.inset.filled") }
                    .tag(SettingsTab.Tab.indicator)
                generalTab
                    .tabItem { Label("General", systemImage: "gearshape") }
                    .tag(SettingsTab.Tab.general)
            }
            .padding(14)
        }
        .frame(minWidth: 500, minHeight: 400)
        .onReceive(permissionTick) { _ in
            isAccessibilityTrusted = AXIsProcessTrusted()
            sources = InputSourceManager.available()
        }
    }

    // MARK: - Banner

    private var permissionBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Accessibility permission needed").fontWeight(.medium)
                Text("LangKeys cannot see your key taps until it is allowed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Open Settings", action: onOpenAccessibilitySettings)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Tabs

    private var keysTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Tap a key on its own to switch input source.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                ForEach(ModifierKey.allCases, id: \.rawValue) { key in
                    HStack(spacing: 10) {
                        Text(key.title)
                            .frame(width: 140, alignment: .leading)

                        Picker("", selection: sourceBinding(for: key)) {
                            Text("None").tag(String?.none)
                            ForEach(sources, id: \.id) { source in
                                Text(source.displayName).tag(String?.some(source.id))
                            }
                        }
                        .labelsHidden()

                        Picker("", selection: sideBinding(for: key)) {
                            Text("Left").tag(NotchSide.left)
                            Text("Right").tag(NotchSide.right)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 110)
                        .disabled(prefs.mappings[key] == nil || !prefs.showsNotchHUD)
                        .help("Which side of the notch this key's flag appears on")
                    }
                }
            }
            .padding(14)
        }
    }

    private var dictationTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Hold a key to dictate in its language", isOn: $prefs.isDictationEnabled)
                    .disabled(!dictation.hasModel)

                Text(
                    "Keep a mapped key pressed, speak once the bars turn red, and let "
                        + "go. The text goes in at the cursor. Pressing another key cancels."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                speechModel

                if let error = dictation.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider()

                textOptions

                Divider()

                Text("Languages").font(.headline)
                Text(
                    "Words of your other languages mostly come out right anyway. Mixed also keeps "
                        + "them in short phrases, where \"nice\" might become \"나이스\"."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                ForEach(ModifierKey.allCases.filter { prefs.mappings[$0] != nil }, id: \.rawValue) {
                    key in
                    let source = sources.first { $0.id == prefs.mappings[key] }
                    HStack(spacing: 10) {
                        Text(key.title)
                            .frame(width: 140, alignment: .leading)
                        if let source, SpeechLanguage(tag: source.language) != nil {
                            Text(source.displayName)
                            Spacer()
                            Toggle("Mixed", isOn: mixedBinding(for: key))
                        } else {
                            Text("\(source?.displayName ?? "Unavailable") — no dictation")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var textOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("End with a full stop", isOn: $prefs.endsWithFullStop)
            Toggle("Keep filler words and repetitions", isOn: $prefs.keepsFillerWords)
            Toggle("Offer to undo at the text cursor", isOn: $prefs.offersUndo)
                .disabled(!prefs.showsCaretBubble)
            HStack {
                Text("Hold for")
                Slider(value: $prefs.holdSeconds, in: 0.2...1, step: 0.1)
                Text("\(prefs.holdSeconds, specifier: "%.1f")s")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .trailing)
            }
        }
    }

    private func mixedBinding(for key: ModifierKey) -> Binding<Bool> {
        Binding(
            get: { prefs.mixedKeys.contains(key) },
            set: { isOn in
                if isOn { prefs.mixedKeys.insert(key) } else { prefs.mixedKeys.remove(key) }
            })
    }

    private var speechModel: some View {
        let size = ByteCountFormatter.string(
            fromByteCount: SpeechModelFiles.totalBytes, countStyle: .file)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                switch dictation.modelState {
                case .unsupported:
                    Text("Dictation needs macOS 14 or later.")
                case .missing:
                    Button("Download Speech Model (\(size))") { dictation.download() }
                case .downloading(let progress):
                    ProgressView(value: progress)
                    Text("\(Int(progress * 100))%").monospacedDigit()
                    Button("Cancel") { dictation.cancelDownload() }
                case .downloaded, .loading, .ready:
                    Text(dictation.modelState == .loading ? "Loading the speech model…" : "Speech model installed (\(size))")
                    Button("Delete") { dictation.deleteModel() }
                }
            }
            Text("Cohere Transcribe 2.0 Nano. It runs on this Mac; what you say never leaves it.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var indicatorTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Toggle("Show a bubble at the text cursor", isOn: $prefs.showsCaretBubble)
                Text(
                    "Shows the flag for a moment after a switch, and how a dictation is going. Some "
                        + "apps do not say where their cursor is; dictation then shows in the notch."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                Toggle("Show the words in it while I speak", isOn: $prefs.showsLiveText)
                    .disabled(!prefs.showsCaretBubble)
                    .padding(.top, 4)
            }

            Divider()

            Toggle("Show the flag in the notch", isOn: $prefs.showsNotchHUD)

            VStack(alignment: .leading, spacing: 8) {
                Picker("", selection: $prefs.flagStaysVisible) {
                    Text("Stays visible, so the current input is always shown").tag(true)
                    Text("Disappears after a moment").tag(false)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()

                if !prefs.flagStaysVisible {
                    HStack {
                        Text("Hide after")
                        Slider(value: $prefs.flagDwellSeconds, in: 0.5...6, step: 0.1)
                        Text("\(prefs.flagDwellSeconds, specifier: "%.1f")s")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                    .padding(.leading, 20)
                }
            }
            .disabled(!prefs.showsNotchHUD)

            Toggle("Open the notch when the pointer comes to it", isOn: $prefs.opensNotchOnHover)

            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Switch input source on key taps", isOn: $prefs.isEnabled)

            VStack(alignment: .leading, spacing: 4) {
                Toggle("Show the menu bar icon", isOn: $prefs.showsMenuBarIcon)
                Text(
                    "With the menu bar icon hidden, open these settings again from Spotlight or "
                        + "the Applications folder."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Toggle("Open at login", isOn: launchAtLoginBinding)

            Divider()

            if AppBuild.isStaging {
                Text("Version \(AppBuild.version). Staging builds do not update themselves.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                updates
            }

            Spacer()

            HStack {
                Spacer()
                Button("Quit \(AppBuild.name)", action: onQuit)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Updates

    private var updates: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Check for updates automatically", isOn: $prefs.checksForUpdates)

            HStack(spacing: 10) {
                Button("Check Now") { updater.checkNow() }
                    .disabled(updater.isBusy)
                Text(updateStatus)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var updateStatus: String {
        switch updater.state {
        case .checking:
            return "Checking…"
        case .installing:
            return "Installing…"
        case .found(let version):
            return "Version \(version) is available."
        case .failed(let message):
            return message
        case .idle, .upToDate:
            guard let last = prefs.lastUpdateCheck else {
                return "Version \(AppVersion.current)."
            }
            let stamp = last.formatted(date: .abbreviated, time: .shortened)
            return "Version \(AppVersion.current) — last checked \(stamp)."
        }
    }

    // MARK: - Bindings

    private func sourceBinding(for key: ModifierKey) -> Binding<String?> {
        Binding(
            get: { prefs.inputSourceID(for: key) },
            set: { prefs.setInputSource($0, for: key) })
    }

    private func sideBinding(for key: ModifierKey) -> Binding<NotchSide> {
        Binding(
            get: { prefs.notchSide(for: key) },
            set: { prefs.setNotchSide($0, for: key) })
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { LoginItem.isEnabled },
            set: { LoginItem.setEnabled($0) })
    }
}
