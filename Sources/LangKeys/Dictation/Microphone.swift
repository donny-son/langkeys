import AVFoundation
import Accelerate

/// Records from the default input as 16 kHz mono samples.
///
/// Opening the input can take a few hundred milliseconds (more over Bluetooth), so that happens
/// on a queue of its own and never holds up the main thread, where the event tap lives.
final class Microphone: @unchecked Sendable {
    private let queue = DispatchQueue(label: "so.dou.langkeys.microphone", qos: .userInitiated)
    /// Only used on `queue`.
    private var engine: AVAudioEngine?

    private let lock = NSLock()
    private var samples: [Float] = []
    private var level: Float = 0

    /// How loud the input is right now, 0...1.
    var currentLevel: Float { lock.withLock { level } }

    /// Whether sound is arriving, which is when it makes sense to start talking.
    var isReceiving: Bool { lock.withLock { !samples.isEmpty } }

    /// The end of what has been recorded so far.
    func snapshot(lastSeconds: Int) -> [Float] {
        lock.withLock { Array(samples.suffix(lastSeconds * Audio.sampleRate)) }
    }

    func start(onFailure: @escaping @Sendable (Error) -> Void) {
        queue.async { [self] in
            lock.withLock {
                samples = []
                level = 0
            }
            do {
                // A new engine each time: one that was made earlier keeps the input device that
                // was the default back then.
                let engine = AVAudioEngine()
                let format = engine.inputNode.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else {
                    throw MicrophoneError.noInput
                }
                let resampler = try Resampler(from: format)
                engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) {
                    [weak self] buffer, _ in
                    self?.append(resampler.convert(buffer))
                }
                engine.prepare()
                try engine.start()
                self.engine = engine
            } catch {
                onFailure(error)
            }
        }
    }

    /// Closes the input and hands over what was recorded, on an arbitrary thread.
    ///
    /// Sound arrives in pieces of up to a tenth of a second. `afterTail` waits for the piece that
    /// is being filled, which has the end of the last word in it.
    func stop(afterTail: Bool = false, completion: @escaping @Sendable ([Float]) -> Void) {
        queue.async { [self] in
            if afterTail, engine != nil { Thread.sleep(forTimeInterval: 0.12) }
            engine?.inputNode.removeTap(onBus: 0)
            engine?.stop()
            engine = nil
            let recorded = lock.withLock {
                defer { samples = [] }
                level = 0
                return samples
            }
            completion(recorded)
        }
    }

    private func append(_ chunk: [Float]) {
        guard !chunk.isEmpty else { return }
        var rms: Float = 0
        vDSP_rmsqv(chunk, 1, &rms, vDSP_Length(chunk.count))
        // -55 dBFS is a quiet room, -15 a voice close to the microphone.
        let target = min(max((20 * log10(max(rms, 1e-6)) + 55) / 40, 0), 1)
        lock.withLock {
            samples += chunk
            level += (target - level) * (target > level ? 0.75 : 0.35)
        }
    }
}

enum MicrophoneError: LocalizedError {
    case noInput
    case denied

    var errorDescription: String? {
        switch self {
        case .noInput: return "No microphone is available."
        case .denied:
            return "LangKeys may not use the microphone. Allow it in System Settings → Privacy & "
                + "Security → Microphone."
        }
    }
}

/// Turns buffers of any format into 16 kHz mono samples.
final class Resampler {
    private let converter: AVAudioConverter
    private let target = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: Double(Audio.sampleRate), channels: 1,
        interleaved: false)!

    init(from format: AVAudioFormat) throws {
        guard let converter = AVAudioConverter(from: format, to: target) else {
            throw MicrophoneError.noInput
        }
        self.converter = converter
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> [Float] {
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else {
            return []
        }
        var isConsumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            guard !isConsumed else {
                status.pointee = .noDataNow
                return nil
            }
            isConsumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = output.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
    }
}
