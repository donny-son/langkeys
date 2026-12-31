import CryptoKit
import Foundation

/// The speech model on disk: Cohere Transcribe 2.0 Nano for Core ML, about 530 MB.
///
/// It is downloaded from a pinned revision, and every file is checked against its hash before it
/// gets its name. So a file that is there is whole, and an interrupted download picks up at the
/// first file that is missing.
struct SpeechModelFiles {
    struct Part {
        let path: String
        let bytes: Int64
        let sha256: String
    }

    static let revision = "11a509d9deaab3369c8fbb9cbb77b9ae5f4420c8"
    private static let base = URL(
        string: "https://huggingface.co/douinc/cohere-transcribe-2.0-nano-coreml/resolve/\(revision)/q8")!

    static let parts: [Part] = [
        Part(
            path: "cohere_decoder_cache_external_v3.mlmodelc/analytics/coremldata.bin", bytes: 243,
            sha256: "59e1059c7766ca10b1bb9117628781d57bbce5109e99dd43a8bef008ddcc62ad"),
        Part(
            path: "cohere_decoder_cache_external_v3.mlmodelc/coremldata.bin", bytes: 1_127,
            sha256: "4aee9019bf9be03b38543480feb7a76e01a415762bd96474f8f2f591705dd277"),
        Part(
            path: "cohere_decoder_cache_external_v3.mlmodelc/metadata.json", bytes: 8_727,
            sha256: "2b0cea92a591f7870656c67c443da500fd7fcaae1cdb9988f09d077533e8cf45"),
        Part(
            path: "cohere_decoder_cache_external_v3.mlmodelc/model.mil", bytes: 198_499,
            sha256: "664cb97f69c9385d15f3fec2d14dea3fb67bd0d69fed42cbcc83d88182a34d4f"),
        Part(
            path: "cohere_decoder_cache_external_v3.mlmodelc/weights/weight.bin", bytes: 167_981_120,
            sha256: "466109cd7329c4c821a9dcd6fe100280aa07a64c7f2882a40788243d6403417f"),
        Part(
            path: "cohere_encoder.mlmodelc/analytics/coremldata.bin", bytes: 243,
            sha256: "c150fc09c261bf8463ba41155267c03c19dbf2be7312077f32c618e26aee574d"),
        Part(
            path: "cohere_encoder.mlmodelc/coremldata.bin", bytes: 540,
            sha256: "576fc238202d7677759121887a2fc97c904a330cafc08d40dbf77b4d83608769"),
        Part(
            path: "cohere_encoder.mlmodelc/metadata.json", bytes: 2_869,
            sha256: "f8514a5765b65fcb6851df62365d1d93b1f2399b587834039532d6e4bf3ee5de"),
        Part(
            path: "cohere_encoder.mlmodelc/model.mil", bytes: 1_301_280,
            sha256: "2b6bcd7b39131ff3b87268781fdcaa14a8c13cef2fd6cb8b48500e23be20c5b8"),
        Part(
            path: "cohere_encoder.mlmodelc/weights/weight.bin", bytes: 359_977_728,
            sha256: "6c7432dab450c7ada136c3b7efaceaac68cbddfba32c0cf664b07e79c8229475"),
        Part(
            path: "vocab.json", bytes: 322_131,
            sha256: "43439bf10b6818ed8df748a119abd0c8bd8d4d783baf5fa470d3a16903311076"),
    ]

    static let totalBytes = parts.reduce(0) { $0 + $1.bytes }

    let directory: URL

    init() {
        directory = Self.root.appendingPathComponent(Self.revision, isDirectory: true)
    }

    private static let root = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LangKeys/SpeechModel", isDirectory: true)

    private func url(_ part: Part) -> URL { directory.appendingPathComponent(part.path) }

    private func has(_ part: Part) -> Bool {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url(part).path)
        return (attributes?[.size] as? NSNumber)?.int64Value == part.bytes
    }

    var isComplete: Bool { Self.parts.allSatisfy(has) }

    /// `progress` runs on an arbitrary thread, with 0...1.
    func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        let files = FileManager.default
        var root = Self.root
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        // It can be downloaded again, so it has no place in a backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? root.setResourceValues(values)

        var done: Int64 = 0
        for part in Self.parts {
            try Task.checkCancellation()
            if !has(part) {
                try await download(part) { [done] bytes in
                    progress(Double(done + min(bytes, part.bytes)) / Double(Self.totalBytes))
                }
            }
            done += part.bytes
            progress(Double(done) / Double(Self.totalBytes))
        }
    }

    private func download(_ part: Part, progress: @escaping @Sendable (Int64) -> Void) async throws {
        let files = FileManager.default
        let target = url(part)
        try files.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)

        let temporary = try await FileDownload(progress: progress)
            .run(Self.base.appendingPathComponent(part.path))
        defer { try? files.removeItem(at: temporary) }
        guard try Self.sha256(of: temporary) == part.sha256 else {
            throw SpeechModelError.corrupt(part.path)
        }
        try? files.removeItem(at: target)
        try files.moveItem(at: temporary, to: target)
    }

    func delete() throws {
        guard FileManager.default.fileExists(atPath: Self.root.path) else { return }
        try FileManager.default.removeItem(at: Self.root)
    }

    private static func sha256(of url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let chunk = try file.read(upToCount: 1 << 20), !chunk.isEmpty {
            hash.update(data: chunk)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

enum SpeechModelError: LocalizedError {
    case http(Int)
    case corrupt(String)

    var errorDescription: String? {
        switch self {
        case .http(let code): return "The model server replied with HTTP \(code)."
        case .corrupt(let file): return "The download of \(file) was damaged. Try again."
        }
    }
}

/// One file download that reports its progress. `URLSession.download(from:delegate:)` does not
/// reliably call a per-task delegate's progress method, so the session has its own delegate.
private final class FileDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let progress: @Sendable (Int64) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private var result: Result<URL, Error>?

    init(progress: @escaping @Sendable (Int64) -> Void) { self.progress = progress }

    func run(_ url: URL) async throws -> URL {
        let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                continuation = $0
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData written: Int64,
        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        // A few hundred updates for the whole model are plenty for a progress bar.
        let step: Int64 = 1 << 20
        if totalBytesWritten / step != (totalBytesWritten - written) / step {
            progress(totalBytesWritten)
        }
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            result = .failure(SpeechModelError.http(http.statusCode))
            return
        }
        // The system deletes `location` as soon as this returns.
        let kept = FileManager.default.temporaryDirectory
            .appendingPathComponent("langkeys-\(UUID().uuidString)")
        result = Result {
            try FileManager.default.moveItem(at: location, to: kept)
            return kept
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        continuation?.resume(
            with: error.map { .failure($0) } ?? result ?? .failure(URLError(.unknown)))
        continuation = nil
    }
}
