import OSLog

// Small stand-ins for the parts of FluidAudio that the two Cohere files use. Not from upstream.

enum ModelNames {
    enum CohereTranscribe {
        static let encoderCompiledFile = "cohere_encoder.mlmodelc"
        static let decoderCacheExternalCompiledFile = "cohere_decoder_cache_external.mlmodelc"
        static let decoderCacheExternalV2CompiledFile = "cohere_decoder_cache_external_v2.mlmodelc"
        static let decoderCacheExternalV3CompiledFile = "cohere_decoder_cache_external_v3.mlmodelc"
    }
}

/// Unified logging only. Messages stay private there, so nothing dictated ends up in a log.
struct AppLogger: Sendable {
    private let logger: Logger

    init(category: String) { logger = Logger(subsystem: "so.dou.langkeys", category: category) }

    func debug(_ message: String) { logger.debug("\(message, privacy: .private)") }
    func info(_ message: String) { logger.info("\(message, privacy: .private)") }
    func warning(_ message: String) { logger.warning("\(message, privacy: .private)") }
}
