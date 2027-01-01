import AVFoundation
import AppKit

/// Holding a mapped key records speech, and letting go types it in that key's language.
///
/// Everything runs on this Mac: the only thing that uses the network is downloading the model.
@MainActor
final class Dictation: ObservableObject {
    static let shared = Dictation()

    enum ModelState: Equatable {
        /// This macOS cannot run the model.
        case unsupported
        case missing
        case downloading(Double)
        case downloaded
        case loading
        case ready
    }

    /// What the notch shows. Nil when there is nothing going on.
    enum Activity: Equatable {
        /// The microphone is not delivering sound yet.
        case opening
        case listening
        case transcribing
        case failed
    }

    @Published private(set) var modelState: ModelState
    /// Why the last download or dictation did not work.
    @Published private(set) var lastError: String?

    /// Reports what the notch should show, and for which key and input source.
    var onActivity: ((Activity?, ModifierKey, InputSource) -> Void)?
    /// Reports how loud the microphone is, 0...1, while listening.
    var onLevel: ((Float) -> Void)?

    /// Reports the words so far, while listening.
    var onLiveText: ((String) -> Void)?
    /// Whether the words so far can be seen anywhere; without that they are not worked out.
    var showsLiveText: () -> Bool = { false }

    /// The text of a dictation went in, and no other dictation is going on.
    var onInserted: (() -> Void)?

    private struct Recording {
        let key: ModifierKey
        let source: InputSource
        let options: SpeechOptions
        let started = Date()
        var isListening = false
    }

    /// A recording ends by itself here, in case the release of the key never arrives.
    private static let maxSeconds: TimeInterval = 300

    private let files = SpeechModelFiles()
    private let microphone = Microphone()
    private var recording: Recording?
    private var ticker: Timer?
    private var downloadTask: Task<Void, Never>?
    /// The loaded model (`SpeechRecognizer`, which cannot be named here because of macOS 13).
    private var loadTask: Task<any Sendable, Error>?
    /// The transcription that was started last. The next one waits for it, so text arrives in the
    /// order it was spoken.
    private var lastTranscription: Task<Void, Never>?
    private var unfinished = 0
    private var liveText: Task<Void, Never>?

    private init() {
        if #available(macOS 14, *) {
            modelState = files.isComplete ? .downloaded : .missing
        } else {
            modelState = .unsupported
        }
        // The key's release would go unnoticed.
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.cancel() }
            }
        }
    }

    var hasModel: Bool {
        switch modelState {
        case .downloaded, .loading, .ready: return true
        case .unsupported, .missing, .downloading: return false
        }
    }

    // MARK: - Model

    /// Brings the model in memory in line with the preference. Loading it ahead of time means the
    /// first dictation does not have to wait.
    func applyPreferences() {
        if Preferences.shared.isDictationEnabled {
            if modelState == .downloaded { load() }
        } else {
            cancel()
            if modelState == .loading || modelState == .ready { modelState = .downloaded }
            loadTask = nil
        }
    }

    /// Downloads the model and turns dictation on.
    func download() {
        guard modelState == .missing else { return }
        lastError = nil
        modelState = .downloading(0)
        requestMicrophone()
        downloadTask = Task {
            do {
                try await files.download { progress in
                    Task { @MainActor in
                        guard case .downloading(let shown) = self.modelState, progress > shown else {
                            return
                        }
                        self.modelState = .downloading(progress)
                    }
                }
                modelState = .downloaded
                Preferences.shared.isDictationEnabled = true
            } catch {
                modelState = .missing
                if !Task.isCancelled { lastError = error.localizedDescription }
            }
            downloadTask = nil
        }
    }

    func cancelDownload() {
        downloadTask?.cancel()
    }

    func deleteModel() {
        guard hasModel else { return }
        Preferences.shared.isDictationEnabled = false
        do {
            try files.delete()
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        modelState = files.isComplete ? .downloaded : .missing
    }

    private func load() {
        guard #available(macOS 14, *) else { return }
        modelState = .loading
        let files = files
        let task = Task<any Sendable, Error> { try await SpeechRecognizer(files: files) }
        loadTask = task
        Task {
            let result = await task.result
            // Dictation was turned off, or on again, while this was loading.
            guard loadTask == task else { return }
            switch result {
            case .success:
                modelState = .ready
            case .failure(let error):
                loadTask = nil
                modelState = .downloaded
                lastError = "The speech model could not be loaded. \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Microphone permission

    func requestMicrophone() {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else { return }
        AVCaptureDevice.requestAccess(for: .audio) { _ in }
    }

    // MARK: - Dictating

    /// A mapped key has been held down on its own. Returns false when that key does not dictate,
    /// so letting go of it counts as an ordinary tap.
    func begin(key: ModifierKey) -> Bool {
        guard Preferences.shared.isEnabled, Preferences.shared.isDictationEnabled, hasModel,
            recording == nil,
            let sourceID = Preferences.shared.inputSourceID(for: key),
            let source = InputSourceManager.available().first(where: { $0.id == sourceID }),
            let language = SpeechLanguage(tag: source.language)
        else { return false }

        // An earlier load may have failed.
        if modelState == .downloaded { load() }

        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            break
        case .notDetermined:
            requestMicrophone()
            return true
        default:
            fail(MicrophoneError.denied, key: key, source: source)
            return true
        }

        lastError = nil
        let options = SpeechOptions(
            language: language, mixedWith: mixedLanguages(for: key, besides: language),
            isVerbatim: Preferences.shared.keepsFillerWords)
        recording = Recording(key: key, source: source, options: options)
        onActivity?(.opening, key, source)
        microphone.start { error in
            Task { @MainActor in
                guard let recording = self.recording else { return }
                self.cancel()
                self.fail(error, key: recording.key, source: recording.source)
            }
        }
        ticker = Timer.scheduledTimer(withTimeInterval: 1 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        startLiveText(options)
        return true
    }

    /// The languages of the other mapped keys, if this key is set to mix them in.
    private func mixedLanguages(
        for key: ModifierKey, besides language: SpeechLanguage
    ) -> [SpeechLanguage]? {
        guard Preferences.shared.mixedKeys.contains(key) else { return nil }
        let ids = Set(Preferences.shared.mappings.values)
        return InputSourceManager.available().filter { ids.contains($0.id) }
            .compactMap { SpeechLanguage(tag: $0.language) }.filter { $0 != language }
    }

    private func startLiveText(_ options: SpeechOptions) {
        guard #available(macOS 14, *), let loadTask else { return }
        let microphone = microphone
        let previous = lastTranscription
        let lexicon = UserDictionary.lexicon()
        liveText = Task { [weak self] in
            await previous?.value
            guard let recognizer = try? await loadTask.value as? SpeechRecognizer else { return }
            await LiveText.run(
                recognizer: recognizer, options: options,
                snapshot: {
                    guard self?.showsLiveText() == true else { return nil }
                    return microphone.snapshot(lastSeconds: LiveText.windowSeconds)
                },
                onText: { text in
                    if !Task.isCancelled { self?.onLiveText?(lexicon.apply(text)) }
                })
        }
    }

    private func tick() {
        guard let recording else { return }
        if !recording.isListening, microphone.isReceiving {
            self.recording?.isListening = true
            onActivity?(.listening, recording.key, recording.source)
        }
        onLevel?(microphone.currentLevel)
        if Date().timeIntervalSince(recording.started) > Self.maxSeconds { finish() }
    }

    /// The key was let go: transcribe what was said and type it.
    func finish() {
        let live = liveText
        guard let recording = takeRecording() else { return }
        guard let loadTask else {
            microphone.stop { _ in }
            onActivity?(nil, recording.key, recording.source)
            return
        }
        unfinished += 1
        onActivity?(.transcribing, recording.key, recording.source)

        // Asked for right here, not in the task below, so a dictation that starts next cannot get
        // to the microphone first.
        let (audio, continuation) = AsyncStream.makeStream(of: [Float].self)
        microphone.stop(afterTail: true) {
            continuation.yield($0)
            continuation.finish()
        }
        let previous = lastTranscription
        lastTranscription = Task {
            var failure: Error?
            var isInserted = false
            do {
                let samples = await audio.first { _ in true } ?? []
                await previous?.value
                // Cancelled, so it stops at the next word.
                await live?.value
                if SpeechGate.hasSpeech(samples), #available(macOS 14, *),
                    let recognizer = try await loadTask.value as? SpeechRecognizer
                {
                    var text = try await recognizer.transcribe(samples, options: recording.options)
                    if !Preferences.shared.endsWithFullStop {
                        text = SpeechLanguage.withoutFinalStop(text)
                    }
                    // After that, so that a full stop said out loud is still written.
                    text = UserDictionary.lexicon().apply(text)
                    if !text.isEmpty {
                        TextInserter.insert(text)
                        isInserted = true
                    }
                }
            } catch {
                failure = error
            }
            unfinished -= 1
            if let failure {
                fail(failure, key: recording.key, source: recording.source)
            } else if unfinished == 0, self.recording == nil {
                onActivity?(nil, recording.key, recording.source)
                if isInserted { onInserted?() }
            }
        }
    }

    /// The held key turned out to be part of a shortcut: throw the recording away.
    func cancel() {
        guard let recording = takeRecording() else { return }
        microphone.stop { _ in }
        onActivity?(unfinished > 0 ? .transcribing : nil, recording.key, recording.source)
    }

    private func takeRecording() -> Recording? {
        ticker?.invalidate()
        ticker = nil
        liveText?.cancel()
        liveText = nil
        defer { recording = nil }
        return recording
    }

    private func fail(_ error: Error, key: ModifierKey, source: InputSource) {
        lastError = error.localizedDescription
        guard recording == nil else { return }
        onActivity?(.failed, key, source)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.recording == nil, self.unfinished == 0 else { return }
            self.onActivity?(nil, key, source)
        }
    }
}
