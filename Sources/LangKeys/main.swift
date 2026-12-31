import AppKit

// Developer aid: `LangKeys --transcribe ko clip.wav…` runs the downloaded model without the UI.
if CommandLine.arguments.dropFirst().first == "--transcribe" {
    DictationCheck.run(Array(CommandLine.arguments.dropFirst(2)))
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
