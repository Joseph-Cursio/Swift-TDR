import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// NFR-1, E89: SwiftPM's temporary directories and the run's scratch directory are scrubbed, only
/// where they are real path components, and before a log is bounded (NO-2).
@Suite("Run path scrub: SwiftPM temporary directories and bounded logs (NFR-1, E89)")
struct RunPathScrubberTests {
    /// No temporary-directory root (E93), so the expectations do not depend on the machine's `TMPDIR`.
    private static let noRoot = MachineRoots()
    private static let scrubber = RunPathScrubber(scratch: "/var/T/td-review-arms/ABC", machineRoots: noRoot)

    @Test("E89: a file, a type or a member named TemporaryDirectory keeps its spelling", arguments: [
        "Tests/FooTests/Support/TemporaryDirectory.swift:20: error: XCTAssertTrue failed",
        "/w/Sources/Foo/TemporaryDirectory.Helper.swift:3: error: boom",
        "Expectation failed: (TemporaryDirectory.isEmpty → false)",
        "let dir = try TemporaryDirectory.create()",
        "MyTemporaryDirectory.cleanup(at: path)",
        "/w/TemporaryDirectory.cached_",
    ])
    func legitimateNames(text: String) {
        #expect(Self.scrubber.scrub(text) == text)
        #expect(RunPathScrubber.temporaryDirectories(in: text) == text)
    }

    @Test("E89: SwiftPM's six-character temporary directory component is scrubbed wherever the path ends", arguments: [
        ("-vfsoverlay /var/folders/wg/x/T/TemporaryDirectory.1dGFzO/vfs.yaml",
         "-vfsoverlay /var/folders/wg/x/T/TemporaryDirectory.<tmp>/vfs.yaml"),
        ("\"/var/folders/wg/x/T/TemporaryDirectory.WV2t4Y\"]", "\"/var/folders/wg/x/T/TemporaryDirectory.<tmp>\"]"),
        ("in /tmp/TemporaryDirectory.Ab12Cd.", "in /tmp/TemporaryDirectory.<tmp>."),
    ])
    func temporaryDirectories(text: String, expected: String) {
        #expect(Self.scrubber.scrub(text) == expected)
        #expect(PackagePaths(root: "/w", machineRoots: Self.noRoot).scrub(text) == expected)
    }

    /// A failed manifest build's log, as `SwiftWorkspace` bounds it, for a run whose scratch is
    /// `scratch` and whose SwiftPM temporary directory ends in `suffix`. The text after the
    /// temporary directory is sized so that a cut of the raw text lands five characters into it.
    private static func manifestLog(scratch: String, suffix: String) -> String {
        let after = "/vfs.yaml " + String(repeating: "f", count: 4_060 - "/vfs.yaml ".count)
        return "error: 'workspace': Invalid manifest (compiled with: [\"\(scratch)/r00/home/.cache\", "
            + "\"/var/folders/wg/x/T/TemporaryDirectory.\(suffix)" + after
    }

    @Test("NO-2, E89: a workspace's failure log is scrubbed before it is bounded, so a cut leaves no per-run fragment")
    func workspaceLogScrubbedBeforeBound() {
        let logs = [("11111111-AAAA", "1dGFzO"), ("22222222-BBBB", "6RdFv9")].map { run, suffix in
            let scratch = "/var/T/td-review-arms/\(run)"
            let workspace = SwiftWorkspace(
                production: .base, workspaceRoot: scratch + "/base/workspace",
                packageRoot: scratch + "/base/workspace", logDirectory: scratch + "/base",
                settings: ArmSettings(scratchRoot: "/var/T/td-review-arms"), scrubber: RunPathScrubber(scratch: scratch)
            )
            let log = Self.manifestLog(scratch: scratch, suffix: suffix)
            return CellResult.boundedLog(workspace.paths.scrub(log))
        }
        #expect(logs[0].hasPrefix("[log truncated]\n"))
        #expect(logs[0] == logs[1])
        #expect(!logs[0].contains("1dGFzO") && !logs[1].contains("6RdFv9"))
    }

    @Test("NO-2, E89: a crash log's run paths are scrubbed before it is bounded, so a cut leaves no per-run fragment")
    func crashLogScrubbedBeforeBound() throws {
        let xunit = #"<testsuites><testsuite><testcase classname="T.A" name="testTraps">"#
            + #"<failure message="crashed"/></testcase></testsuite></testsuites>"#
        let logs = try ["11111111-AAAA", "22222222-BBBB"].map { run in
            let scratch = "/var/T/td-review-arms/\(run)"
            // Sized so a cut of the raw text lands four characters into the run component.
            let printed = String(repeating: "e", count: 500) + " cache at \(scratch)/r00/home "
                + String(repeating: "p", count: 3_963)
            let console = [
                "Test Case '-[T.A testTraps]' started.",
                printed,
                "error: Process '/X/xctest -XCTest T.A/testTraps /p/T.xctest' exited with unexpected signal code 5",
            ].joined(separator: "\n")
            let reader = XCTestResultReader(
                packageRoot: scratch + "/r00/workspace", locator: nil, run: RunPathScrubber(scratch: scratch),
                dialect: .darwin
            )
            return try #require(reader.read(xunit: Data(xunit.utf8), console: console).tests.first?.cell?.log)
        }
        #expect(logs[0].hasPrefix("[log truncated]\n"))
        #expect(logs[0] == logs[1])
    }
}
