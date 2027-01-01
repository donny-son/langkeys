import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let tapController = EventTapController()
    private let notchHUD = NotchHUD()
    private let caretBubble = MainActor.assumeIsolated { CaretBubble() }
    private let corrector = MainActor.assumeIsolated { WordCorrector() }
    private let correctionShortcut = GlobalShortcut(id: 1)
    private let phraseMenu = MainActor.assumeIsolated { PhraseMenu() }
    private let phrasesShortcut = GlobalShortcut(id: 2)
    /// The dictation being shown, to move it to the notch when there is no text cursor.
    private var shownDictation: (activity: Dictation.Activity, flag: String, side: NotchSide)?
    private let settingsController = SettingsWindowController()
    private var permissionTimer: Timer?
    private var selectionObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppBuild.quitOther()
        NSApp.mainMenu = Self.editMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageLeft

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        settingsController.onOpenAccessibilitySettings = { [weak self] in
            self?.requestAccessibilityPermission()
        }

        tapController.onSwitch = { [weak self] key, sourceID in
            self?.presentSwitch(for: key, sourceID: sourceID)
        }

        tapController.onHoldStart = { key in
            MainActor.assumeIsolated { Dictation.shared.begin(key: key) }
        }
        tapController.onHoldEnd = { MainActor.assumeIsolated { Dictation.shared.finish() } }
        tapController.onHoldCancel = { MainActor.assumeIsolated { Dictation.shared.cancel() } }
        Dictation.shared.onActivity = { [weak self] activity, key, source in
            self?.presentDictation(activity, key: key, source: source)
        }
        Dictation.shared.onLevel = { [weak self] in
            self?.notchHUD.level = $0
            self?.caretBubble.level = $0
        }
        let offerUndo = { [weak self] in
            guard Preferences.shared.offersUndo, Preferences.shared.showsCaretBubble else { return }
            MainActor.assumeIsolated { self?.caretBubble.offerUndo { TextInserter.undo() } }
        }
        Dictation.shared.onInserted = offerUndo
        phraseMenu.onInserted = offerUndo
        phraseMenu.onEdit = { [weak self] in
            SettingsTab.shared.selected = .phrases
            self?.settingsController.show()
        }
        phrasesShortcut.onPress = { [weak self] in
            self?.tapController.shortcutWasUsed()
            MainActor.assumeIsolated { self?.phraseMenu.open() }
        }
        tapController.onInput = { [weak self] place in
            MainActor.assumeIsolated { self?.caretBubble.withdrawUndo(unlessAt: place) }
        }
        Dictation.shared.onLiveText = { [weak self] in self?.caretBubble.text = $0 }
        Dictation.shared.showsLiveText = { [weak self] in
            Preferences.shared.showsLiveText && self?.caretBubble.placement == .placed
        }
        caretBubble.onPlacementChange = { [weak self] in self?.showDictationInNotchIfNeeded() }

        correctionShortcut.onPress = { [weak self] in
            self?.tapController.shortcutWasUsed()
            MainActor.assumeIsolated { self?.corrector.begin() }
        }

        // A pinned flag has to survive a display change, which forces the panel to be rebuilt.
        notchHUD.pinnedFlagProvider = { [weak self] in
            guard Preferences.shared.showsNotchHUD, Preferences.shared.flagStaysVisible else {
                return nil
            }
            return self?.currentFlagAndSide()
        }

        notchHUD.currentSourceProvider = {
            InputSourceManager.current().map { ($0.flag ?? $0.badge, $0.name) }
        }
        notchHUD.onOpenSettings = { [weak self] in self?.settingsController.show() }

        selectionObserver = InputSourceManager.observeSelectionChange { [weak self] in
            self?.updateStatusTitle()
            self?.pinCurrentFlagIfNeeded()
        }
        Preferences.shared.onChange = { [weak self] in self?.applyPreferences() }

        applyPreferences()
        startTapOrWaitForPermission()
        pinCurrentFlagIfNeeded()
        // A release would replace the build being tried.
        if !AppBuild.isStaging { Updater.shared.start() }

        // With no menu bar icon there is nothing to click, so open settings on launch.
        if !Preferences.shared.showsMenuBarIcon {
            settingsController.show()
        }

        // Developer aid: `LangKeys --preview-notch` plays the animation without needing a
        // real keystroke (or Accessibility permission).
        if CommandLine.arguments.contains("--preview-notch") {
            let sources = InputSourceManager.available()
            let flags = sources.compactMap(\.flag)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.notchHUD.show(flag: flags.first ?? "🇺🇸", on: .left)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
                self?.notchHUD.show(flag: flags.dropFirst().first ?? "🇰🇷", on: .right)
            }
            let steps: [Dictation.Activity] = [.opening, .listening, .transcribing, .failed]
            for (index, step) in steps.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 6 + 2 * Double(index)) {
                    [weak self] in
                    self?.notchHUD.show(activity: step, flag: "🇰🇷", on: .right)
                    if step == .listening { self?.notchHUD.level = 0.8 }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 14) { [weak self] in
                self?.notchHUD.endActivity()
                self?.pinCurrentFlagIfNeeded()
            }
        }
    }

    /// Clicking the app in Spotlight, Finder, or the Dock while it is already running.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settingsController.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        tapController.stop()
        Updater.shared.stop()
        permissionTimer?.invalidate()
        if let selectionObserver {
            DistributedNotificationCenter.default().removeObserver(selectionObserver)
        }
    }

    // MARK: - Event tap lifecycle

    private func startTapOrWaitForPermission() {
        if tapController.start() {
            permissionTimer?.invalidate()
            permissionTimer = nil
            updateStatusTitle()
            return
        }
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) {
            [weak self] _ in
            self?.startTapOrWaitForPermission()
        }
    }

    private func requestAccessibilityPermission() {
        let options =
            [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
        NSWorkspace.shared.open(
            URL(
                string:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
            )!)
        startTapOrWaitForPermission()
    }

    // MARK: - Notch HUD

    private func presentSwitch(for key: ModifierKey, sourceID: String) {
        guard Preferences.shared.showsNotchHUD || Preferences.shared.showsCaretBubble else { return }
        // The switch has just landed, so the current source is the one we want a flag for.
        let source =
            InputSourceManager.current().flatMap { $0.id == sourceID ? $0 : nil }
            ?? InputSourceManager.available().first { $0.id == sourceID }
        guard let flag = source?.flag ?? source?.badge else { return }
        if Preferences.shared.showsNotchHUD {
            notchHUD.show(flag: flag, on: Preferences.shared.notchSide(for: key))
        }
        if Preferences.shared.showsCaretBubble {
            MainActor.assumeIsolated { caretBubble.show(flag: flag) }
        }
    }

    @MainActor
    private func presentDictation(
        _ activity: Dictation.Activity?, key: ModifierKey, source: InputSource
    ) {
        if let activity {
            let flag = source.flag ?? source.badge
            shownDictation = (activity, flag, Preferences.shared.notchSide(for: key))
            if Preferences.shared.showsCaretBubble {
                caretBubble.show(activity: activity, flag: flag)
            }
            showDictationInNotchIfNeeded()
        } else {
            shownDictation = nil
            caretBubble.end()
            notchHUD.endActivity()
            pinCurrentFlagIfNeeded()
        }
    }

    /// With the notch flag turned off, the notch still shows a dictation that the bubble cannot:
    /// a microphone that is on should be visible.
    @MainActor
    private func showDictationInNotchIfNeeded() {
        guard let shown = shownDictation else { return }
        if Preferences.shared.showsNotchHUD || !Preferences.shared.showsCaretBubble
            || caretBubble.placement == .none
        {
            notchHUD.show(activity: shown.activity, flag: shown.flag, on: shown.side)
        } else {
            notchHUD.endActivity()
        }
    }

    /// The flag for whatever input source is active now, and the side it belongs on.
    private func currentFlagAndSide() -> (flag: String, side: NotchSide)? {
        guard let source = InputSourceManager.current() else { return nil }
        guard let flag = source.flag ?? source.badge as String? else { return nil }
        return (flag, Preferences.shared.notchSide(forSourceID: source.id))
    }

    /// In pinned mode the notch mirrors the input source however it was changed — a key tap,
    /// the input menu, or another app.
    private func pinCurrentFlagIfNeeded() {
        guard Preferences.shared.showsNotchHUD, Preferences.shared.flagStaysVisible,
            let pinned = currentFlagAndSide()
        else { return }
        notchHUD.show(flag: pinned.flag, on: pinned.side)
    }

    /// Pushes preference changes into the pieces that cannot observe them directly.
    private func applyPreferences() {
        updateStatusTitle()
        MainActor.assumeIsolated { Dictation.shared.applyPreferences() }
        statusItem.isVisible = Preferences.shared.showsMenuBarIcon

        correctionShortcut.set(Preferences.shared.correctionShortcut)
        phrasesShortcut.set(Preferences.shared.phrasesShortcut)

        notchHUD.setOpensOnHover(Preferences.shared.opensNotchOnHover)

        if Preferences.shared.showsNotchHUD {
            notchHUD.applyDwellSettings()
            pinCurrentFlagIfNeeded()
        } else {
            notchHUD.hideImmediately()
        }
    }

    // MARK: - Status item

    private func updateStatusTitle() {
        guard let button = statusItem.button else { return }
        let current = InputSourceManager.current()

        if let flag = current?.flag {
            button.image = nil
            // Emoji ignore the menu bar's tint, so size them explicitly and nudge the
            // baseline to sit centered like a template image would.
            button.attributedTitle = NSAttributedString(
                string: flag,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 15),
                    .baselineOffset: -1,
                ])
        } else if let badge = current?.badge {
            button.image = nil
            button.attributedTitle = NSAttributedString(
                string: badge, attributes: [.font: NSFont.systemFont(ofSize: 13)])
        } else {
            button.title = ""
            button.image = NSImage(
                systemSymbolName: "keyboard", accessibilityDescription: AppBuild.name)
        }

        if AppBuild.isStaging {
            let title = NSMutableAttributedString(attributedString: button.attributedTitle)
            title.append(
                NSAttributedString(
                    string: " STG",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 9, weight: .heavy),
                        .foregroundColor: NSColor.systemRed,
                    ]))
            button.attributedTitle = title
        }

        button.toolTip = current.map { "\(AppBuild.name) — \($0.name)" } ?? AppBuild.name
        button.appearsDisabled = !AXIsProcessTrusted() || !Preferences.shared.isEnabled
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let sources = InputSourceManager.available()

        if !AXIsProcessTrusted() {
            let item = NSMenuItem(
                title: "⚠︎ Grant Accessibility Permission…",
                action: #selector(openAccessibilitySettings), keyEquivalent: "")
            item.target = self
            menu.addItem(item)
            menu.addItem(.separator())
        }

        if AppBuild.isStaging {
            menu.addItem(disabledItem("\(AppBuild.name) \(AppBuild.version)"))
            menu.addItem(.separator())
        }

        if let current = InputSourceManager.current() {
            menu.addItem(disabledItem("Current: \(current.displayName)"))
            menu.addItem(.separator())
        }

        menu.addItem(disabledItem("Tap a key on its own to switch"))
        for key in ModifierKey.allCases {
            menu.addItem(mappingItem(for: key, sources: sources))
        }

        menu.addItem(.separator())

        let enabled = NSMenuItem(
            title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
        enabled.target = self
        enabled.state = Preferences.shared.isEnabled ? .on : .off
        menu.addItem(enabled)

        if Dictation.shared.hasModel {
            let dictation = NSMenuItem(
                title: "Hold a Key to Dictate", action: #selector(toggleDictation), keyEquivalent: "")
            dictation.target = self
            dictation.state = Preferences.shared.isDictationEnabled ? .on : .off
            menu.addItem(dictation)
        }

        let correct = NSMenuItem(
            title: "Correct Selected Word", action: #selector(correctWord), keyEquivalent: "")
        correct.target = self
        if let shortcut = Preferences.shared.correctionShortcut { correct.title += "  \(shortcut.title)" }
        menu.addItem(correct)

        let phrases = NSMenuItem(title: "Saved Phrases", action: nil, keyEquivalent: "")
        if let shortcut = Preferences.shared.phrasesShortcut { phrases.title += "  \(shortcut.title)" }
        MainActor.assumeIsolated { phrases.submenu = phraseMenu.make(Preferences.shared.phrases) }
        menu.addItem(phrases)

        let hud = NSMenuItem(
            title: "Show Flag in Notch", action: #selector(toggleNotchHUD), keyEquivalent: "")
        hud.target = self
        hud.state = Preferences.shared.showsNotchHUD ? .on : .off
        menu.addItem(hud)

        let login = NSMenuItem(
            title: "Open at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())

        let settings = NSMenuItem(
            title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let updates = NSMenuItem(
            title: Updater.shared.isBusy ? "Checking for Updates…" : "Check for Updates…",
            action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        updates.isEnabled = !Updater.shared.isBusy
        if !AppBuild.isStaging { menu.addItem(updates) }

        let quit = NSMenuItem(
            title: "Quit \(AppBuild.name)", action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")
        menu.addItem(quit)
    }

    /// Never seen, as LangKeys has no menus of its own, but ⌘V and the like work through it.
    static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = edit
        let menu = NSMenu()
        // The first one is the app's own.
        menu.addItem(NSMenuItem())
        menu.addItem(item)
        return menu
    }

    private func mappingItem(for key: ModifierKey, sources: [InputSource]) -> NSMenuItem {
        let assignedID = Preferences.shared.inputSourceID(for: key)
        let assigned = sources.first { $0.id == assignedID }
        let item = NSMenuItem(title: key.title, action: nil, keyEquivalent: "")

        let submenu = NSMenu()
        let none = NSMenuItem(title: "None", action: #selector(assignSource(_:)), keyEquivalent: "")
        none.target = self
        none.representedObject = Assignment(key: key, sourceID: nil)
        none.state = assignedID == nil ? .on : .off
        submenu.addItem(none)
        submenu.addItem(.separator())

        for source in sources {
            let sourceItem = NSMenuItem(
                title: source.displayName, action: #selector(assignSource(_:)), keyEquivalent: "")
            sourceItem.target = self
            sourceItem.representedObject = Assignment(key: key, sourceID: source.id)
            sourceItem.state = source.id == assignedID ? .on : .off
            submenu.addItem(sourceItem)
        }

        // Show a stale mapping (source no longer enabled) rather than pretending it is unset.
        if let assignedID, assigned == nil {
            submenu.addItem(.separator())
            submenu.addItem(disabledItem("Unavailable: \(assignedID)"))
        }

        submenu.addItem(.separator())
        submenu.addItem(disabledItem("Flag appears at"))
        let currentSide = Preferences.shared.notchSide(for: key)
        for side in [NotchSide.left, .right] {
            let sideItem = NSMenuItem(
                title: side == .left ? "Left of Notch" : "Right of Notch",
                action: #selector(assignSide(_:)), keyEquivalent: "")
            sideItem.target = self
            sideItem.representedObject = SideChoice(key: key, side: side)
            sideItem.state = side == currentSide ? .on : .off
            submenu.addItem(sideItem)
        }

        item.submenu = submenu
        item.attributedTitle = attributedMapping(
            key: key, value: assigned?.displayName ?? (assignedID == nil ? "—" : "unavailable"))
        return item
    }

    private func attributedMapping(key: ModifierKey, value: String) -> NSAttributedString {
        let text = NSMutableAttributedString(string: key.title + "  ")
        text.append(
            NSAttributedString(
                string: value,
                attributes: [.foregroundColor: NSColor.secondaryLabelColor]))
        return text
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    // MARK: - Actions

    private struct Assignment {
        let key: ModifierKey
        let sourceID: String?
    }

    private struct SideChoice {
        let key: ModifierKey
        let side: NotchSide
    }

    @objc private func assignSource(_ sender: NSMenuItem) {
        guard let assignment = sender.representedObject as? Assignment else { return }
        Preferences.shared.setInputSource(assignment.sourceID, for: assignment.key)
    }

    @objc private func assignSide(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? SideChoice else { return }
        Preferences.shared.setNotchSide(choice.side, for: choice.key)
        // Show the result straight away so the choice is obvious.
        if let sourceID = Preferences.shared.inputSourceID(for: choice.key),
            let source = InputSourceManager.available().first(where: { $0.id == sourceID }),
            let flag = source.flag ?? source.badge as String?
        {
            notchHUD.show(flag: flag, on: choice.side)
        }
    }

    @objc private func toggleEnabled() {
        Preferences.shared.isEnabled.toggle()
    }

    @objc private func toggleDictation() {
        Preferences.shared.isDictationEnabled.toggle()
    }

    @MainActor @objc private func correctWord() {
        // The menu has the keyboard until it is gone.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            MainActor.assumeIsolated { self?.corrector.begin() }
        }
    }

    @objc private func toggleNotchHUD() {
        Preferences.shared.showsNotchHUD.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        LoginItem.setEnabled(!LoginItem.isEnabled)
    }

    @objc private func openSettings() {
        settingsController.show()
    }

    @MainActor @objc private func checkForUpdates() {
        Updater.shared.checkNow()
    }

    @objc private func openAccessibilitySettings() {
        requestAccessibilityPermission()
    }
}
