import Accelerate

/// Tells a recording with somebody speaking from one of a quiet room. Asked to transcribe
/// silence, the model may make up a sentence, and that would be typed into the user's document.
enum SpeechGate {
    private static let frame = Audio.sampleRate * 3 / 100  // 30 ms

    static func hasSpeech(_ samples: [Float]) -> Bool {
        let levels = stride(from: 0, to: samples.count - frame + 1, by: frame).map { start -> Float in
            var rms: Float = 0
            samples.withUnsafeBufferPointer {
                vDSP_rmsqv($0.baseAddress! + start, 1, &rms, vDSP_Length(frame))
            }
            return 20 * log10(max(rms, 1e-6))
        }
        // Opening the microphone gives a moment of digital silence, which says nothing about how
        // quiet the room is.
        .filter { $0 > -80 }
        guard !levels.isEmpty else { return false }
        // The quietest moments are the room; speech stands well above it, for more than a click.
        let room = levels.sorted()[levels.count / 10]
        let threshold = min(max(room + 9, -55), -35)
        return levels.filter { $0 > threshold }.count >= 5
    }
}
