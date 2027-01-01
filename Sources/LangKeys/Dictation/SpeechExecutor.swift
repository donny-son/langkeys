import Foundation

/// Runs speech work on one queue of its own, each step inside an autorelease pool.
///
/// On Swift's shared threads the Core ML arrays a pass leaves behind are only let go when a thread
/// happens to go idle. With live text, 60 passes took the app from 24 to 510 MB.
enum SpeechExecutor {
    static func run<T: Sendable>(_ work: @Sendable () async throws -> T) async throws -> T {
        // macOS 14 cannot choose where a task runs, and keeps the memory until it goes idle.
        guard #available(macOS 15, *) else { return try await work() }
        return try await withTaskExecutorPreference(Queue.shared) { try await work() }
    }

    @available(macOS 15, *)
    private final class Queue: TaskExecutor {
        static let shared = Queue()
        private let queue = DispatchQueue(label: "so.dou.langkeys.speech", qos: .userInitiated)

        func enqueue(_ job: consuming ExecutorJob) {
            let job = UnownedJob(job)
            queue.async {
                autoreleasepool { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
            }
        }
    }
}
