// swift-tools-version: 6.0
// M0 probe package (§16 M0): every Swift Testing and XCTest result shape revid's outcome reader
// must map (SW-1, SW-1a, SW-3, SW-19). Not built by the root package; run ./run.sh.
import PackageDescription

let package = Package(
    name: "StreamProbe",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ProbeLib"),
        .testTarget(name: "SwiftTestingProbeTests", dependencies: ["ProbeLib"]),
        .testTarget(name: "XCTestProbeTests", dependencies: ["ProbeLib"]),
        // Kept apart so the trap does not take the other probes' results with it (SW-19).
        .testTarget(name: "CrashProbeTests", dependencies: ["ProbeLib"]),
    ]
)
