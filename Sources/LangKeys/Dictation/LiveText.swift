import Foundation

/// Transcribes a recording again and again while it grows, to show the words so far.
///
/// What it writes is only shown. The text that is inserted comes from the whole recording.
@available(macOS 14, *)
enum LiveText {
    /// How much of the end of a long recording a pass looks at; one window of the model.
    static let windowSeconds = 28
    private static let interval: TimeInterval = 0.6
    /// On a Mac this slow the text would trail far behind, and a pass could hold up the final one.
    private static let maxPassSeconds: TimeInterval = 2

    /// Runs until the task is cancelled.
    /// - Parameter snapshot: The end of the recording so far, or nil while there is nothing to
    ///   show the text on.
    static func run(
        recognizer: SpeechRecognizer, options: SpeechOptions,
        snapshot: @MainActor () -> [Float]?, onText: @MainActor (String) -> Void
    ) async {
        var pause = interval
        while true {
            try? await Task.sleep(for: .seconds(pause))
            guard !Task.isCancelled else { return }
            pause = interval
            // Anything shorter is guesswork, and room noise comes back as made-up words.
            guard let samples = await snapshot(), samples.count >= Audio.sampleRate,
                SpeechGate.hasSpeech(samples)
            else { continue }

            let started = Date()
            let text = try? await recognizer.transcribe(samples, options: options, isLive: true)
            let seconds = Date().timeIntervalSince(started)
            guard !Task.isCancelled else { return }
            // An empty pass is a slip, or noise; the words before it still hold.
            if let text, !text.isEmpty { await onText(unfinished(text)) }
            if seconds > maxPassSeconds { return }
            // Never busy more than half of the time.
            pause = max(interval - seconds, seconds)
        }
    }

    /// The model ends what it has heard with a full stop, but the sentence goes on.
    static func unfinished(_ text: String) -> String {
        var text = Substring(text)
        while let last = text.last, ".。".contains(last) { text.removeLast() }
        return String(text)
    }
}
