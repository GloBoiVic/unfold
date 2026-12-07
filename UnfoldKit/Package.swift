// swift-tools-version: 6.2
import PackageDescription

// UnfoldKit holds the app's logic (storage, transcription, processing) so it
// can be tested quickly on the Mac with `swift test`, without a simulator.
let package = Package(
    name: "UnfoldKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "UnfoldKit", targets: ["UnfoldKit"]),
    ],
    targets: [
        .target(
            name: "UnfoldKit",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // A new fixture also goes into ValidationHost.xcodeproj (a resource of
        // ValidationHostTests, its files in the synchronized folder's exceptions),
        // which runs these tests on an iPhone. See docs/research/iphone-validation.md.
        .testTarget(
            name: "UnfoldKitTests",
            dependencies: ["UnfoldKit"],
            resources: [.copy("Fixtures/TestJournal.json"), .copy("Fixtures/LegacyJournal"), .copy("Fixtures/MemoryBenchmark")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
