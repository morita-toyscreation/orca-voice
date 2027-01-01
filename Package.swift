// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "orca-voice",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "OrcaVoiceCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(
            name: "orca-voice",
            dependencies: ["OrcaVoiceCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "OrcaVoiceCoreTests",
            dependencies: ["OrcaVoiceCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
