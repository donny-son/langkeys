// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LangKeys",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "CohereASR", path: "Sources/CohereASR", exclude: ["LICENSE", "README.md"]),
        .executableTarget(
            name: "LangKeys", dependencies: ["CohereASR"], path: "Sources/LangKeys",
            exclude: ["Dictionary/README.md"]),
    ]
)
