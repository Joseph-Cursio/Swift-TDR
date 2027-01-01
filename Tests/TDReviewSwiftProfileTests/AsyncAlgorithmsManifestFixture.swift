import Foundation
@testable import TDReviewSwiftProfile

/// E91: swift-async-algorithms' manifest shape (issue #11), and swift-case-paths' environment-conditioned
/// target append, for ``ManifestStaticNotionTests``.
enum AsyncAlgorithmsManifestFixture {
    /// swift-async-algorithms #451's `Package.swift`, trimmed: availability macros in top-level
    /// constants (inside `#if`), traits, test-support targets under `Sources/`, and
    /// `if Context.environment[…] == nil { package.dependencies += […] } else { … }`.
    static let manifest = """
        // swift-tools-version: 6.2

        import PackageDescription
        import CompilerPluginSupport

        let AsyncAlgorithms_v1_0 = "AvailabilityMacro=AsyncAlgorithms 1.0:macOS 10.15"
        #if compiler(>=6.0) && swift(>=6.0)
        let AsyncAlgorithms_v1_1 = "AvailabilityMacro=AsyncAlgorithms 1.1:macOS 15.0, visionOS 2.0"
        #else
        let AsyncAlgorithms_v1_1 = "AvailabilityMacro=AsyncAlgorithms 1.1:macOS 15.0"
        #endif

        let availabilityMacros: [SwiftSetting] = [
          .enableExperimentalFeature(AsyncAlgorithms_v1_0),
          .enableExperimentalFeature(AsyncAlgorithms_v1_1),
        ]

        let package = Package(
          name: "swift-async-algorithms",
          products: [
            .library(name: "AsyncAlgorithms", targets: ["AsyncAlgorithms"]),
            .library(name: "AsyncStreaming", targets: ["AsyncStreaming"]),
          ],
          traits: [
            .default(enabledTraits: []),
            .trait(name: "UnstableAsyncStreaming", description: "Unstable async streaming."),
          ],
          targets: [
            .target(
              name: "AsyncAlgorithms",
              dependencies: [.product(name: "DequeModule", package: "swift-collections")],
              swiftSettings: availabilityMacros + [.enableExperimentalFeature("StrictConcurrency=complete")]
            ),
            .target(
              name: "AsyncStreaming",
              dependencies: [.product(name: "DequeModule", package: "swift-collections")],
              exclude: ["NNNN-async-streaming.md"],
              swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
            ),
            .target(
              name: "AsyncSequenceValidation",
              dependencies: ["_CAsyncSequenceValidationSupport", "AsyncAlgorithms"],
              swiftSettings: availabilityMacros
            ),
            .systemLibrary(name: "_CAsyncSequenceValidationSupport"),
            .target(
              name: "AsyncAlgorithms_XCTest",
              dependencies: ["AsyncAlgorithms", "AsyncSequenceValidation"],
              swiftSettings: availabilityMacros
            ),
            .testTarget(
              name: "AsyncAlgorithmsTests",
              dependencies: [
                .target(name: "AsyncAlgorithms"),
                .target(name: "AsyncSequenceValidation", condition: .when(platforms: [.macOS, .linux])),
                .target(name: "AsyncAlgorithms_XCTest", condition: .when(platforms: [.macOS, .linux])),
              ],
              swiftSettings: availabilityMacros
            ),
            .testTarget(
              name: "AsyncStreamingTests",
              dependencies: ["AsyncStreaming"],
              swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
            ),
          ]
        )

        if Context.environment["SWIFTCI_USE_LOCAL_DEPS"] == nil {
          package.dependencies += [
            .package(
              url: "https://github.com/apple/swift-collections.git",
              from: "1.7.0",
              traits: [.trait(name: "UnstableContainersPreview", condition: .when(traits: ["UnstableAsyncStreaming"]))]
            )
          ]
        } else {
          package.dependencies += [
            .package(path: "../swift-collections")
          ]
        }
        """
    static let paths = [
        "Package.swift",
        "Sources/AsyncAlgorithms/AsyncDebounceSequence.swift",
        "Sources/AsyncAlgorithms_XCTest/ValidationTest.swift",
        "Sources/AsyncSequenceValidation/Test.swift",
        "Sources/AsyncStreaming/AsyncReader.swift",
        "Sources/AsyncStreaming/NNNN-async-streaming.md",
        "Sources/_CAsyncSequenceValidationSupport/module.modulemap",
        "Tests/AsyncAlgorithmsTests/TestDebounce.swift",
        "Tests/AsyncStreamingTests/AsyncReaderTests.swift",
    ]

    /// swift-case-paths' shape: an environment-conditioned block that appends a test target, so the
    /// targets are not read (E85) and the convention applies.
    static let appendsTarget = manifest.replacingOccurrences(
        of: "  package.dependencies += [\n    .package(path: \"../swift-collections\")\n  ]\n}",
        with: "  package.targets.append(.testTarget(name: \"LocalTests\"))\n}"
    )

    static func side(_ manifest: String, paths: [String] = paths) -> SwiftPackageSide {
        SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths), manifest: manifest,
            manifestName: "Package.swift", paths: paths
        )
    }
}
