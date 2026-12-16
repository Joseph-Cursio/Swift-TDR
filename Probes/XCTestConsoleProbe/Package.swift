// swift-tools-version: 6.0
// SW-26, SW-3: the XCTest console shapes Probes/StreamProbe lacks, all of which build on Linux and
// macOS. Not built by the root package; run ./run.sh or ./run-linux.sh.
import PackageDescription

let package = Package(
    name: "XCTestConsoleProbe",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ConsoleLib"),
        .testTarget(name: "FirstTests", dependencies: ["ConsoleLib"]),
        // The same class and method names as FirstTests: Linux's XCTest lines do not name the module.
        .testTarget(name: "SecondTests", dependencies: ["ConsoleLib"]),
    ]
)
