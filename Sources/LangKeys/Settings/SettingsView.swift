import SwiftUI

struct SettingsView: View {
    @ObservedObject var prefs = Preferences.shared
    @ObservedObject var updater = Updater.shared
    @State private var sources: [InputSource] = InputSourceManager.available()
    @State private var isAccessibilityTrusted = AXIsProcessTrusted()
    @State private var isMissingSystemShortcut = false

    var onOpenAccessibilitySettings: () -> Void = {}
    var onQuit: () -> Void = {}

    private let permissionTick = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            if !isAccessibilityTrusted {
                permissionBanner
                    .padding([.horizontal, .top], 14)
            }

            if isMissingSystemShortcut {
                shortcutBanner
                    .padding([.horizontal, .top], 14)
            }

            TabView {
                keysTab
                    .tabItem { Label("Keys", systemImage: "keyboard") }
                notchTab
                    .tabItem { Label("Notch", systemImage: "rectangle.topthird.inset.filled") }
                generalTab
                    .tabItem { Label("General", systemImage: "gearshape") }
            }
            .padding(14)
        }
        .frame(minWidth: 500, minHeight: 400)
        .onAppear(perform: checkSystemShortcut)
        .onReceive(permissionTick) { _ in
            isAccessibilityTrusted = AXIsProcessTrusted()
            sources = InputSourceManager.available()
            checkSystemShortcut()
        }
    }

    /// Korean, Japanese, Chinese and Vietnamese input methods only switch reliably through
    /// the system's own shortcut, so a mapping to one of them needs it turned on.
    private func checkSystemShortcut() {
        isMissingSystemShortcut = prefs.mappings.values.contains(
            where: InputSourceManager.isMissingSystemShortcut(forSourceID:))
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

    private var shortcutBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("A keyboard shortcut needs to be on").fontWeight(.medium)
                Text(
                    "Switching to Korean, Japanese, Chinese or Vietnamese can miss without it. "
                        + "In Keyboard → Keyboard Shortcuts → Input Sources, turn on "
                        + "“Select the previous input source”."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Open Settings") {
                NSWorkspace.shared.open(
                    URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
            }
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

    private var notchTab: some View {
        VStack(alignment: .leading, spacing: 14) {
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

            updates

            Spacer()

            HStack {
                Spacer()
                Button("Quit LangKeys", action: onQuit)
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
