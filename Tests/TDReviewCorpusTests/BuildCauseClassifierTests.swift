@testable import TDReviewCorpus
import Testing

@Suite("§16 M0: buildability causes from canned build lines, first rule wins")
struct BuildCauseClassifierTests {
    private static func cause(_ evidence: BuildSideEvidence) -> BuildCauseReading {
        BuildCauseClassifier.classify(evidence)
    }

    @Test("E81: TD-Review's unmet cutoff is cutoff-failed, ahead of every other rule; a built side records either")
    func cutoffFailed() {
        let unmet = "head: cutoff 2025-03-14 could not be met for swift-nio: no version tagged by then satisfied the "
            + "manifests within 3 rounds, so they keep the version SwiftPM chose (EX-10)"
        let reading = Self.cause(BuildSideEvidence(
            disclosures: ["head resolved: cutoff 2025-03-14 (no Package.resolved)", unmet],
            diagnostics: ["Sources/A/A.swift:1:1: error: cannot find 'x' in scope"]
        ))
        #expect(reading == BuildCauseReading(cause: .cutoffFailed, evidence: unmet))
        let unapplied = "base has no Package.resolved; cutoff 2025-03-14 not applied: swift package resolve exited 1, "
            + "so the build resolved dependencies itself (EX-10)"
        #expect(BuildCauseClassifier.cutoffReading([unapplied])?.cause == .cutoffFailed)
        #expect(BuildCauseClassifier.cutoffReading([unmet])?.evidence == unmet)
        #expect(BuildCauseClassifier.cutoffReading(["base resolved: cutoff 2025-03-14 (no Package.resolved)"]) == nil)
    }

    @Test("A cutoff not applied on the cutoff pins yields to the build's own named cause, else decides")
    func cutoffNotApplied() {
        let unapplied = "head has no Package.resolved; cutoff 2026-06-01 not applied: swift package resolve failed "
            + "on the cutoff pins, so the build resolved dependencies itself (EX-10)"
        let access = "the package at '/private/tmp/run/head/does-not-exist' cannot be accessed (error opening it)"
        let named = Self.cause(BuildSideEvidence(disclosures: [unapplied], unlocated: [access]))
        #expect(named.cause == .dependencyResolution)
        #expect(named.evidence == "the package at '<abs>/does-not-exist' cannot be accessed (error opening it)")
        let resolution = "error: Dependencies could not be resolved because root depends on 'swift-nio' 2.0.0..<3.0.0."
        let generic = Self.cause(BuildSideEvidence(disclosures: [unapplied], log: [resolution]))
        #expect(generic.cause == .dependencyResolution)
        let compiler = Self.cause(BuildSideEvidence(
            disclosures: [unapplied], diagnostics: ["Sources/A/A.swift:1:1: error: cannot find 'x' in scope"]
        ))
        #expect(compiler.cause == .compilerOrLanguage)
        let alone = Self.cause(BuildSideEvidence(disclosures: [unapplied], details: ["the build stopped"]))
        #expect(alone == BuildCauseReading(cause: .cutoffFailed, evidence: unapplied))
    }

    @Test("A failed first, unbounded resolve is no cutoff cause on a broken side, but is on a built one")
    func firstResolveFailed() {
        let unapplied = "base has no Package.resolved; cutoff 2026-10-28 not applied: swift package resolve failed, "
            + "so the build resolved dependencies itself (EX-10)"
        let noManifest = "error: Could not find Package.swift in this directory or any of its parent directories."
        let logged = Self.cause(BuildSideEvidence(disclosures: [unapplied], log: ["Fetching...", noManifest]))
        #expect(logged == BuildCauseReading(cause: .other, evidence: noManifest))
        let alone = Self.cause(BuildSideEvidence(disclosures: [unapplied]))
        #expect(alone == BuildCauseReading(cause: .other, evidence: unapplied))
        let named = Self.cause(BuildSideEvidence(
            disclosures: [unapplied], diagnostics: ["Sources/A/A.swift:1:1: error: cannot find 'x' in scope"]
        ))
        #expect(named.cause == .compilerOrLanguage)
        let built = BuildCauseClassifier.cutoffReading([unapplied])
        #expect(built == BuildCauseReading(cause: .cutoffFailed, evidence: unapplied))
    }

    @Test("SwiftPM resolution and fetch failures are dependency-resolution, ahead of a located error")
    func dependencyResolution() {
        let lines = [
            "error: Dependencies could not be resolved because root depends on 'swift-nio' 2.0.0..<3.0.0 and root "
                + "depends on 'swift-nio' 1.0.0..<2.0.0.",
            "error: Failed to clone repository https://github.com/owner/missing.git:",
            "fatal: unable to access 'https://github.com/owner/repo.git/': Could not resolve host: github.com",
            "error: Couldn’t get the list of tags:",
        ]
        for line in lines {
            let reading = Self.cause(BuildSideEvidence(
                details: ["the workspace did not build after repair"], log: ["Building for debugging...", line]
            ))
            #expect(reading.cause == .dependencyResolution, "\(line)")
            #expect(reading.evidence == line)
        }
        let both = Self.cause(BuildSideEvidence(
            diagnostics: ["Sources/A/A.swift:3:5: error: cannot find 'f' in scope"],
            log: ["error: Failed to clone repository https://github.com/owner/missing.git:"]
        ))
        #expect(both.cause == .dependencyResolution)
    }

    @Test("An unavailable UIKit module is platform, though it is a located compiler error")
    func platform() {
        let reading = Self.cause(BuildSideEvidence(
            diagnostics: ["Sources/App/View.swift:1:8: error: no such module 'UIKit'"],
            details: ["Sources/App/View.swift does not build"]
        ))
        #expect(reading == BuildCauseReading(
            cause: .platform, evidence: "Sources/App/View.swift:1:8: error: no such module 'UIKit'"
        ))
        let glibc = "<run>/base/workspace/Sources/N/N.swift:2:8: error: no such module 'Glibc'"
        let linux = Self.cause(BuildSideEvidence(log: [glibc]))
        #expect(linux.cause == .platform)
        let version = Self.cause(BuildSideEvidence(log: [
            "error: the library 'Lib' requires macos 10.13, but depends on the product 'NIO' which requires "
                + "macos 10.15",
        ]))
        #expect(version.cause == .platform)
    }

    @Test("tuning-1's iOS-only packages under the Swift Build system are platform, not other")
    func swiftBuildPlatform() {
        let lines = [
            "Sources/CameraButton.swift:25:8 unable to resolve module dependency: 'UIKit'",
            "Zero Bounce iOS SDK/ZBMultiPartRequest.swift:10:8 unable to resolve module dependency: "
                + "'MobileCoreServices'",
            ".build/artifacts/workspace/OneSignalCore/OneSignalCore.xcframework While building for macOS, no "
                + "library for this platform was found in "
                + "'.build/artifacts/workspace/OneSignalCore/OneSignalCore.xcframework'.",
        ]
        for line in lines {
            let reading = Self.cause(BuildSideEvidence(unlocated: [line], details: ["did not build"]))
            #expect(reading == BuildCauseReading(cause: .platform, evidence: line), "\(line)")
        }
        let uiImage = "Sources/swift_toast/Models/ImageSource.swift:13:22: error: cannot find type 'UIImage' in scope"
        #expect(Self.cause(BuildSideEvidence(diagnostics: [uiImage])).cause == .platform)
        for name in ["Uniform", "uiState", "uid", "UITheme", "UIImageCache"] {
            let local = "Sources/A/A.swift:3:5: error: cannot find type '\(name)' in scope"
            #expect(Self.cause(BuildSideEvidence(diagnostics: [local])).cause == .compilerOrLanguage, "\(name)")
        }
        let other = "Sources/A/A.swift:1:8 unable to resolve module dependency: 'MyLocalModule'"
        #expect(Self.cause(BuildSideEvidence(unlocated: [other])).cause == .other)
    }

    @Test("A binary target's archive that does not download is dependency-resolution")
    func binaryDownload() {
        let line = "failed downloading 'https://github.com/The-Wand/Binary/blob/main/Wand-2.0.0.xcframework.zip?raw=1' "
            + "which is required by binary target 'Wand': badResponseStatusCode(404)"
        let reading = Self.cause(BuildSideEvidence(unlocated: [line]))
        #expect(reading == BuildCauseReading(cause: .dependencyResolution, evidence: line))
    }

    @Test("A region-isolation sending error and treatAllWarnings(as:) unavailable are compiler-or-language")
    func compilerOrLanguage() {
        let sending = "Sources/AsyncAlgorithms/AsyncChannel.swift:40:12: error: sending 'element' risks causing "
            + "data races"
        let reading = Self.cause(BuildSideEvidence(
            diagnostics: [sending], details: ["Sources/AsyncAlgorithms/AsyncChannel.swift does not build"]
        ))
        #expect(reading == BuildCauseReading(cause: .compilerOrLanguage, evidence: sending))
        let manifest = Self.cause(BuildSideEvidence(
            details: ["Package.swift does not build"],
            log: [
                "/private/tmp/ws/Package.swift:56:8: error: 'treatAllWarnings(as:_:)' is unavailable",
                "error: 'workspace': Invalid manifest (compiled with: [\"/usr/bin/swiftc\"])",
            ]
        ))
        #expect(manifest == BuildCauseReading(
            cause: .compilerOrLanguage,
            evidence: "<abs>/Package.swift:56:8: error: 'treatAllWarnings(as:_:)' is unavailable"
        ))
        let tools = Self.cause(BuildSideEvidence(log: [
            "error: package 'old' is using Swift tools version 3.1.0 which is no longer supported",
        ]))
        #expect(tools.cause == .compilerOrLanguage)
        let detailOnly = Self.cause(BuildSideEvidence(details: ["Sources/A/A.swift does not build"]))
        #expect(detailOnly.cause == .compilerOrLanguage)
    }

    @Test("A stopped build or a link error is other, with the first line there is as evidence")
    func other() {
        let stopped = Self.cause(BuildSideEvidence(details: ["the build showed no progress for 600 s and was stopped"]))
        #expect(stopped == BuildCauseReading(
            cause: .other, evidence: "the build showed no progress for 600 s and was stopped"
        ))
        let link = Self.cause(BuildSideEvidence(log: [
            "[2 / 6] Linking",
            "<run>/head/workspace/Package.swift: SwiftTests-product: clang: error: linker command failed with "
                + "exit code 1",
            "error: Build failed",
        ]))
        #expect(link.cause == .other)
        #expect(link.evidence?.contains("linker command failed") == true)
        #expect(Self.cause(BuildSideEvidence()) == BuildCauseReading(cause: .other, evidence: nil))
        let unlocated = Self.cause(BuildSideEvidence(unlocated: ["the link failed"], details: ["did not build"]))
        #expect(unlocated == BuildCauseReading(cause: .other, evidence: "the link failed"))
    }

    @Test("NFR-1: evidence loses escapes and absolute paths, keeps URLs and TD-Review's placeholders, and is bounded")
    func scrubbing() {
        let colored = "\u{1B}[1;31merror: \u{1B}[1;39mbad\u{1B}[0;0m at /Users/someone/x/File.swift:3"
        #expect(EvidenceScrubber.scrub(colored) == "error: bad at <abs>/File.swift:3")
        let url = "error: Failed to clone repository https://github.com/owner/repo.git:"
        #expect(EvidenceScrubber.scrub(url) == url)
        let placeholder = "<run>/base/workspace/A.swift:1:1: error: x"
        #expect(EvidenceScrubber.scrub(placeholder) == placeholder)
        #expect(EvidenceScrubber.scrub("in '/var/folders/a/b/T/c'") == "in '<abs>/c'")
        #expect(EvidenceScrubber.scrub("<home>/Xcode.app/usr/a.h:3:1: error: boom, HOME=<home>")
            == "<abs>/a.h:3:1: error: boom, HOME=<home>")
        let long = String(repeating: "x", count: 400)
        #expect(EvidenceScrubber.scrub(long).count == EvidenceScrubber.limit)
        #expect(BuildSideEvidence.lines("[log truncated]\n  a  \n\n\u{1B}[0mb") == ["a", "b"])
    }
}
