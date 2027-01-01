import CohereASR
import CoreML
import Foundation

enum Audio {
    /// What the speech model takes: 16 kHz mono.
    static let sampleRate = 16_000
}

/// Runs the speech model, one recording after another.
@available(macOS 14, *)
actor SpeechRecognizer {
    private let pipeline = CoherePipeline()
    private let models: CoherePipeline.LoadedModels

    init(files: SpeechModelFiles) async throws {
        // On the CPU: the Neural Engine spends a long time compiling the model at launch, and on
        // some Macs it decodes garbage with these files (FluidAudio #1242).
        models = try await CoherePipeline.loadModels(
            encoderDir: files.directory, decoderDir: files.directory, vocabDir: files.directory,
            model: .transcribe2Nano, computeUnits: .cpuOnly)
        // The first pass after a load is slow; spend it here, not on a dictation.
        _ = try? await pipeline.transcribeLong(
            audio: [Float](repeating: 0, count: Audio.sampleRate), models: models, language: .english)
    }

    /// `samples` are 16 kHz mono, in -1...1.
    /// A live pass is only shown, so it does not get a second try: it comes back empty instead.
    func transcribe(
        _ samples: [Float], options: SpeechOptions, isLive: Bool = false
    ) async throws -> String {
        var audio = samples
        // The model invents sentences on very short audio: give it at least a second.
        if audio.count < Audio.sampleRate {
            audio += [Float](repeating: 0, count: Audio.sampleRate - audio.count)
        }
        // More than one 35 s window is cut at pauses: dictated speech has them, and then no
        // overlapping text has to be merged.
        let isLong = Float(audio.count) / Float(Audio.sampleRate) > CohereAsrConfig.maxAudioSeconds
        let recording = audio
        func run(_ language: CohereAsrConfig.Language?) async throws -> String {
            let result = try await SpeechExecutor.run { [pipeline, models] in
                try await pipeline.transcribeLong(
                    audio: recording, models: models, language: language,
                    transcriptMode: options.isVerbatim ? .verbatim : .clean,
                    chunking: isLong
                        ? .pauseAligned(maxSeconds: 28, searchSeconds: 10) : .automatic)
            }
            return options.language.finish(result.text)
        }

        guard let others = options.mixedWith else { return try await run(options.language.model) }
        let detected = try await run(nil)
        guard SpeechLanguage.hasOtherScript(detected, than: [options.language] + others) else {
            return detected
        }
        return isLive ? "" : try await run(options.language.model)
    }
}
