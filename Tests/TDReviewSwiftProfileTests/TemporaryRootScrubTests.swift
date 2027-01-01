import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// NFR-1, E93: the machine's temporary-directory root reads `<tmp>` wherever the run's paths are
/// scrubbed, only where it is a whole path prefix, and before a log is bounded (NO-2).
@Suite("Temporary-directory root scrub: <tmp> across machines (NFR-1, E93)")
struct TemporaryRootScrubTests {
    private static let macRoot = MachineRoots(temporary: ["/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/"])
    private static let linuxRoot = MachineRoots(temporary: ["/tmp"])

    @Test("E93: the root is known with and without /private, without its trailing slash")
    func spellings() {
        #expect(Self.macRoot.roots.map(\.spelling).contains("/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T"))
        #expect(Self.macRoot.roots.map(\.spelling).contains("/private/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T"))
        #expect(Self.linuxRoot.roots.map(\.spelling).contains("/tmp"))
        #expect(Self.linuxRoot.roots.map(\.spelling).contains("/private/tmp"))
        #expect(MachineRoots(temporary: ["", "/", "//", "tmp"]).roots.isEmpty)
    }

    @Test("E93: a path under the root, in any spelling, reads <tmp>", arguments: [
        ("\"-vfsoverlay\", \"/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/TemporaryDirectory.<tmp>/vfs.yaml\"",
         "\"-vfsoverlay\", \"<tmp>/TemporaryDirectory.<tmp>/vfs.yaml\""),
        ("open /private/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/cache.db failed",
         "open <tmp>/cache.db failed"),
        ("TMPDIR=/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T", "TMPDIR=<tmp>"),
        ("in /var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T.", "in <tmp>."),
        ("[\"/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/a\", "
            + "\"/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/b\"]",
         "[\"<tmp>/a\", \"<tmp>/b\"]"),
    ])
    func macPaths(text: String, expected: String) {
        #expect(Self.macRoot.scrub(text) == expected)
    }

    @Test("E93: a path that only contains the root's spelling keeps it", arguments: [
        "/Users/me/tmp/x.swift:3: error: boom",
        "Tests/FooTests/tmp/Fixture.swift",
        "/tmpfiles/a and /tmp-cache/b and /tmp.d/c",
        "<run>/tmp/home",
        "let path = base + \"x/tmp\"",
    ])
    func ordinaryPaths(text: String) {
        #expect(Self.linuxRoot.scrub(text) == text)
    }

    @Test("E93: a Linux /tmp path reads <tmp>, and macOS's /private/tmp with it", arguments: [
        ("-o /tmp/TemporaryDirectory.<tmp>/m", "-o <tmp>/TemporaryDirectory.<tmp>/m"),
        ("cd /private/tmp/x", "cd <tmp>/x"),
        ("(/tmp)", "(<tmp>)"),
    ])
    func linuxPaths(text: String, expected: String) {
        #expect(Self.linuxRoot.scrub(text) == expected)
    }

    @Test("E93: the root in a file URL or glued to an option or response file reads <tmp>", arguments: [
        ("NSFilePath=/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/x, "
            + "NSURL=file:///var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/x",
         "NSFilePath=<tmp>/x, NSURL=file://<tmp>/x"),
        ("file:///private/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/a", "file://<tmp>/a"),
        ("XCTAssertEqual failed: (\"file:///var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/fixture.json\")",
         "XCTAssertEqual failed: (\"file://<tmp>/fixture.json\")"),
        ("ld: warning: directory not found for option '-L/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T/lib'",
         "ld: warning: directory not found for option '-L<tmp>/lib'"),
    ])
    func urlAndOptionPaths(text: String, expected: String) {
        #expect(Self.macRoot.scrub(text) == expected)
    }

    @Test("E93: /tmp glued to a one-letter option or after @ reads <tmp>; inside a word it keeps its spelling",
          arguments: [
              ("-I/tmp/x -L/tmp/x -F/tmp/x -o/tmp/x @/tmp/x", "-I<tmp>/x -L<tmp>/x -F<tmp>/x -o<tmp>/x @<tmp>/x"),
              ("\"-L/private/tmp/y\"", "\"-L<tmp>/y\""),
              ("my-x/tmp/a a-L/tmp/b me@/tmp/c x--L/tmp/d", "my-x/tmp/a a-L/tmp/b me@/tmp/c x--L/tmp/d"),
              ("http://host/tmp/a", "http://host/tmp/a"),
          ])
    func gluedLinuxPaths(text: String, expected: String) {
        #expect(Self.linuxRoot.scrub(text) == expected)
    }

    @Test("E93: a root other than this machine's keeps its spelling, so only the machine's own is scrubbed")
    func otherRoot() {
        let text = "/var/folders/zz/other/T/x"
        #expect(Self.macRoot.scrub(text) == text)
    }

    @Test("E93: the run scrub replaces the scratch directory first, then the root, then SwiftPM's suffix")
    func runScrubOrder() {
        let root = "/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T"
        let scrubber = RunPathScrubber(scratch: root + "/td-review-arms/ABC", machineRoots: Self.macRoot)
        let text = "\(root)/td-review-arms/ABC/R11/home \(root)/TemporaryDirectory.1dGFzO/vfs.yaml "
            + "\(root)/td-review-arms/OLD"
        let scrubbed = "<run>/R11/home <tmp>/TemporaryDirectory.<tmp>/vfs.yaml <tmp>/td-review-arms/OLD"
        #expect(scrubber.scrub(text) == scrubbed)
        #expect(PackagePaths(root: "/w", machineRoots: Self.macRoot).scrub("\(root)/x") == "<tmp>/x")
        #expect(PackagePaths(root: "/w", run: scrubber).scrub("/w/Package.swift \(root)/x") == "Package.swift <tmp>/x")
    }

    /// swift-custom-dump #166's failed manifest build, as SwiftPM prints it on a machine whose
    /// temporary-directory root is `root`, for the run whose scratch is `scratch`.
    private static func manifestLog(root: String, scratch: String) -> String {
        let toolchain = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain"
        let command = [
            "\(toolchain)/usr/bin/swiftc", "-vfsoverlay", "\(root)/TemporaryDirectory.WV2t4Y/vfs.yaml",
            "-L", "\(toolchain)/usr/lib/swift/pm/ManifestAPI", "-lPackageDescription",
            "-package-description-version", "6.1.0", "Package.swift", "-o",
            "\(root)/TemporaryDirectory.WV2t4Y/workspace-manifest",
        ].map { "\"\($0)\"" }.joined(separator: ", ")
        let excerpt = String(repeating: "x", count: 3_900)
        return "error: 'workspace': Invalid manifest (compiled with: [\(command)])\n"
            + "\(scratch)/base/workspace/Package.swift:56:8: error: 'treatAllWarnings(as:_:)' is unavailable\n"
            + excerpt
    }

    @Test("NFR-1, NO-2: two machines' failed-manifest logs read the same after the scrub and the bound")
    func workspaceLogsAgreeAcrossMachines() {
        let machines = [
            ("/var/folders/wg/j61t3zdj5xqcgkjyqph7td2h0000gn/T", "11111111-AAAA"),
            ("/var/folders/q2/zz9_8k0000gn/T", "22222222-BBBB"),
        ]
        let logs = machines.map { root, run in
            let temporary = MachineRoots(temporary: [root + "/"])
            let scratch = "\(root)/td-review-arms/\(run)"
            let workspace = SwiftWorkspace(
                production: .base, workspaceRoot: scratch + "/base/workspace",
                packageRoot: scratch + "/base/workspace", logDirectory: scratch + "/base",
                settings: ArmSettings(scratchRoot: root + "/td-review-arms"),
                scrubber: RunPathScrubber(scratch: scratch, machineRoots: temporary)
            )
            return CellResult.boundedLog(workspace.paths.scrub(Self.manifestLog(root: root, scratch: scratch)))
        }
        #expect(logs[0] == logs[1])
        #expect(logs[0].contains("\"<tmp>/TemporaryDirectory.<tmp>/workspace-manifest\""))
        #expect(!logs[0].contains("/var/folders"))
    }
}
