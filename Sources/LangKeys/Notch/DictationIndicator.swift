import SwiftUI

/// The small sign beside the flag that says what a dictation is doing.
struct DictationIndicator: View {
    let activity: Dictation.Activity
    /// 0...1
    let level: CGFloat

    /// The middle bars move most, so the row reads as a voice.
    private let bars: [CGFloat] = [0.5, 0.85, 1, 0.65]

    var body: some View {
        switch activity {
        case .opening, .listening:
            HStack(spacing: 2.5) {
                ForEach(bars.indices, id: \.self) { index in
                    Capsule()
                        .fill(activity == .listening ? Color.red : Color.gray)
                        .frame(width: 3, height: 4 + 12 * level * bars[index])
                }
            }
            .animation(.easeOut(duration: 0.1), value: level)
        case .transcribing:
            TimelineView(.periodic(from: .now, by: 0.15)) { context in
                let lit = Int(context.date.timeIntervalSinceReferenceDate / 0.15) % 3
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(.white.opacity(index == lit ? 1 : 0.35))
                            .frame(width: 4, height: 4)
                    }
                }
            }
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.yellow)
        }
    }
}
