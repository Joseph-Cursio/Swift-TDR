// swift-tools-version:6.2
import PackageDescription

// Layout follows the PRD's split (§11): a language-neutral core, one language
// profile per ecosystem, and the `td-review` CLI on top. The profile is linked in
// as a library for now; §11 asks for a separate executable speaking a versioned
// JSON protocol, which comes once the operations it carries are settled.
//
// Swift 6 language mode everywhere, nonisolated by default: the core drives
// builds, subprocesses and AST work off the main actor.
let swiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("MemberImportVisibility")
]

let package = Package(
    name: "TDReview",
    platforms: [
        // SW-25: macOS first (M1). Linux is SW-26 (M3).
        .macOS(.v15)
    ],
    products: [
        .executable(name: "td-review", targets: ["td-review"]),
        .executable(name: "doc-lint", targets: ["doc-lint"]),
        .executable(name: "corpus", targets: ["corpus"]),
        .library(name: "TDReviewCore", targets: ["TDReviewCore"]),
        .library(name: "TDReviewSwiftProfile", targets: ["TDReviewSwiftProfile"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.0"),
        // 604 matches the Swift 6.4 toolchain, the only one supported in M1 (§12.8).
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "604.0.0"),
        // SHA-256 for body hashes (SW-13) and synthetic tree keys (IN-2);
        // forwards to CryptoKit on Apple platforms and keeps Linux (M3) open.
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0"),
        // CF-1: `.td-review.yml`. Composed as a node tree, so errors name the line (E57).
        .package(url: "https://github.com/jpsim/Yams.git", from: "6.2.0"),
        // Runs Specs/Features as tests. Only the TDReviewSpecs test target uses it, and it has no
        // dependencies of its own.
        .package(url: "https://github.com/Joseph-Cursio/SwiftGherkin.git", from: "0.1.0")
    ],
    targets: [
        .target(
            name: "TDReviewCore",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "Yams", package: "Yams")
            ],
            swiftSettings: swiftSettings
        ),
        .target(
            name: "TDReviewSwiftProfile",
            dependencies: [
                "TDReviewCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax")
            ],
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "td-review",
            dependencies: [
                "TDReviewCore",
                "TDReviewSwiftProfile",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ],
            swiftSettings: swiftSettings
        ),
        // The M0 doc-lint (PRD reading guide): every requirement, decision and section reference
        // resolves. Foundation only, so it never depends on the code it checks.
        .target(
            name: "DocLint",
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "doc-lint",
            dependencies: ["DocLint"],
            swiftSettings: swiftSettings
        ),
        // M0's random-sample arm (§13.3, §16): the corpus frame, seeded draws and run sheets. The
        // GitHub and network code lives here only, never in TDReviewCore or TDReviewSwiftProfile.
        .target(
            name: "TDReviewCorpus",
            dependencies: ["TDReviewCore", "TDReviewSwiftProfile"],
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "corpus",
            dependencies: [
                "TDReviewCorpus",
                "TDReviewCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "DocLintTests",
            dependencies: ["DocLint", "TDReviewCore"],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "TDReviewCoreTests",
            dependencies: ["TDReviewCore"],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "TDReviewSwiftProfileTests",
            dependencies: ["TDReviewSwiftProfile", "TDReviewCore"],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "TDReviewCorpusTests",
            dependencies: ["TDReviewCorpus", "TDReviewCore", "TDReviewSwiftProfile"],
            swiftSettings: swiftSettings
        ),
        // The living documentation (Specs/README.md): every scenario in Specs/Features is a test case.
        .testTarget(
            name: "TDReviewSpecs",
            dependencies: [
                // Specs/Features/command runs it.
                "td-review",
                "TDReviewCore",
                "TDReviewSwiftProfile",
                .product(name: "Gherkin", package: "SwiftGherkin"),
                .product(name: "GherkinTesting", package: "SwiftGherkin"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax")
            ],
            path: "Specs/TDReviewSpecs",
            swiftSettings: swiftSettings
        )
    ]
)
