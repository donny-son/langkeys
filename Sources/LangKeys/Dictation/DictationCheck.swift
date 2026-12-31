import AVFoundation

/// `LangKeys --transcribe <language tag> <audio file>…` prints what the model writes, and how
/// long it took.
enum DictationCheck {
    static func run(_ arguments: [String]) -> Never {
        guard #available(macOS 14, *), let language = SpeechLanguage(tag: arguments.first) else {
            print("usage: LangKeys --transcribe <language> <file>…  (needs macOS 14)")
            exit(2)
        }
        Task.detached {
            do {
                var started = Date()
                let recognizer = try await SpeechRecognizer(files: SpeechModelFiles())
                print(String(format: "load %.2fs", Date().timeIntervalSince(started)))
                for path in arguments.dropFirst() {
                    let samples = try read(URL(fileURLWithPath: path))
                    started = Date()
                    let text = try await recognizer.transcribe(samples, language: language)
                    print(
                        String(
                            format: "%@ %.1fs in %.2fs speech=%d: %@",
                            (path as NSString).lastPathComponent,
                            Double(samples.count) / Double(Audio.sampleRate),
                            Date().timeIntervalSince(started), SpeechGate.hasSpeech(samples) ? 1 : 0,
                            text))
                }
                exit(0)
            } catch {
                print("failed: \(error.localizedDescription)")
                exit(1)
            }
        }
        dispatchMain()
    }

    private static func read(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let resampler = try Resampler(from: file.processingFormat)
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { return [] }
        try file.read(into: buffer)
        return resampler.convert(buffer)
    }
}
