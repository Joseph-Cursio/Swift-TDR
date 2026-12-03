// swift-tools-version: 6.0
import PackageDescription

// M0 width probe (E101): how many Swift Testing tests are running when a test process dies.
let package = Package(name: "WidthProbe", targets: [
    .target(name: "Lib"),
    .testTarget(name: "LibTests", dependencies: ["Lib"]),
])
