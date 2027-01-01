import AppKit
import SwiftUI

/// Borderless, non-activating panel that floats over everything, for the notch and the
/// bubble at the text cursor.
/// Settings mirror boring.notch's `BoringNotchWindow`.
final class OverlayPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)

        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        // Closing the settings window hides the app to hand focus back, and deactivating
        // hides panels by default. Neither may take the flag off the notch.
        canHide = false
        hidesOnDeactivate = false
        level = .mainMenu + 3
        collectionBehavior = [.fullScreenAuxiliary, .stationary, .canJoinAllSpaces, .ignoresCycle]
    }

    /// For the one panel that has a text field.
    var takesKeyboard = false

    override var canBecomeKey: Bool { takesKeyboard }
    override var canBecomeMain: Bool { false }
}

/// Takes the first click. LangKeys is never the active app when a panel is used, and a view
/// otherwise spends that click on activating it.
final class OverlayHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
