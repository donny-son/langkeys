import AppKit
import SwiftUI

/// Shows a shortcut, and records another one when clicked.
struct ShortcutButton: View {
    @Binding var shortcut: Shortcut?
    /// Already used for something else in LangKeys.
    let taken: Shortcut?
    @State private var monitor: Any?

    var body: some View {
        HStack {
            Button(monitor != nil ? "Press a shortcut…" : shortcut?.title ?? "Off") {
                monitor == nil ? record() : stop()
            }
            if shortcut != nil, monitor == nil {
                Button { shortcut = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .help("Turn off")
                    .accessibilityLabel("Turn off the shortcut")
            }
        }
        .onDisappear(perform: stop)
    }

    private func record() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stop()
            } else if let new = Shortcut(event: event), new != taken {
                shortcut = new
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
