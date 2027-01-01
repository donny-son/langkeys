import AVFoundation

/// `LangKeys --transcribe <language tag> <audio file>…` prints what the model writes, and how
/// long it took. With `--live` before the language it plays each file at the speed of speech and
/// prints the live text, then how long the final text took after the end.
///
/// `ko+en` instead of a language stands for Korean mixed with English, and `--verbatim` before it
/// keeps the filler words.
enum DictationCheck {
    static func run(_ arguments: [String]) -> Never {
        let isLive = arguments.contains("--live")
        let isVerbatim = arguments.contains("--verbatim")
        let arguments = arguments.filter { !$0.hasPrefix("--") }
        let languages = (arguments.first ?? "").split(separator: "+")
            .compactMap { SpeechLanguage(tag: String($0)) }
        guard #available(macOS 14, *), let language = languages.first else {
            print("usage: LangKeys --transcribe <language> <file>…  (needs macOS 14)")
            exit(2)
        }
        let options = SpeechOptions(
            language: language, mixedWith: languages.count > 1 ? Array(languages.dropFirst()) : nil,
            isVerbatim: isVerbatim)
        Task.detached {
            do {
                var started = Date()
                let recognizer = try await SpeechRecognizer(files: SpeechModelFiles())
                print(String(format: "load %.2fs", Date().timeIntervalSince(started)))
                for path in arguments.dropFirst() {
                    let samples = try read(URL(fileURLWithPath: path))
                    if isLive { try await playLive(samples, recognizer, options) }
                    started = Date()
                    let text = try await recognizer.transcribe(samples, options: options)
                    print(
                        String(
                            format: "%@ %.1fs in %.2fs speech=%d: %@",
                            (path as NSString).lastPathComponent,
                            Double(samples.count) / Double(Audio.sampleRate),
                            Date().timeIntervalSince(started), SpeechGate.hasSpeech(samples) ? 1 : 0,
                            text))
                    let written = Lexicon(languages: UserDictionary.languages(tags: languages.map(\.model.rawValue)))
                        .apply(text)
                    if written != text { print("  with the built-in dictionary: \(written)") }
                }
                exit(0)
            } catch {
                print("failed: \(error.localizedDescription)")
                exit(1)
            }
        }
        dispatchMain()
    }

    @available(macOS 14, *)
    private static func playLive(
        _ samples: [Float], _ recognizer: SpeechRecognizer, _ options: SpeechOptions
    ) async throws {
        let began = Date()
        let live = Task {
            await LiveText.run(
                recognizer: recognizer, options: options,
                snapshot: {
                    let heard = Int(Date().timeIntervalSince(began) * Double(Audio.sampleRate))
                    return samples.prefix(heard).suffix(LiveText.windowSeconds * Audio.sampleRate)
                },
                onText: { print(String(format: "  %5.2fs %@", Date().timeIntervalSince(began), $0)) })
        }
        try await Task.sleep(for: .seconds(Double(samples.count) / Double(Audio.sampleRate)))
        let ended = Date()
        live.cancel()
        await live.value
        print(String(format: "  live stopped after %.3fs", Date().timeIntervalSince(ended)))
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
