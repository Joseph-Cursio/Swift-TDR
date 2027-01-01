import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// NFR-1, E114: the home directory reads `<home>`, so a report does not name the user whose account holds
/// the toolchain, and reads alike on another account.
@Suite("Home directory scrub: <home> across accounts (NFR-1, E114)")
struct HomeDirectoryScrubTests {
    private static let roots = MachineRoots(temporary: ["/var/folders/wg/x/T/"], home: ["/Users/sam"])
    private static let developer = "/Users/sam/Xcode-27.3.app/Contents/Developer"

    @Test("E114: a path under the home directory, in the forms the tools print, reads <home>", arguments: [
        ("error: Process '\(developer)/usr/bin/xctest -XCTest T.A/b' exited with unexpected signal code 11",
         "error: Process '<home>/Xcode-27.3.app/Contents/Developer/usr/bin/xctest -XCTest T.A/b' "
            + "exited with unexpected signal code 11"),
        ("[\"-L\", \"\(developer)/usr/lib\", \"-F\(developer)/F\"]",
         "[\"-L\", \"<home>/Xcode-27.3.app/Contents/Developer/usr/lib\", "
            + "\"-F<home>/Xcode-27.3.app/Contents/Developer/F\"]"),
        ("-load-plugin-executable /Users/sam/p#M -fmodules-cache-path=/Users/sam/c",
         "-load-plugin-executable <home>/p#M -fmodules-cache-path=<home>/c"),
        ("NSURL=file:///Users/sam/Library/x, HOME=/Users/sam", "NSURL=file://<home>/Library/x, HOME=<home>"),
    ])
    func homePaths(text: String, expected: String) {
        #expect(Self.roots.scrub(text) == expected)
    }

    @Test("E114: another account, another directory and an installed Xcode keep their spelling", arguments: [
        "/Users/samantha/x and /Users/sam.old/y and /Users/other/z",
        "/Applications/Xcode.app/Contents/Developer/usr/bin/xctest",
        "Tests/T/Users/sam/Fixture.swift:3: error: boom",
        "sam",
    ])
    func otherPaths(text: String) {
        #expect(Self.roots.scrub(text) == text)
    }

    @Test("E114: `/`, an empty and a relative HOME are no root")
    func noRoot() {
        #expect(MachineRoots(home: ["/", "", "sam", "~"]).roots.isEmpty)
    }

    @Test("E114: of two nested roots the inner one is replaced, and a directory that is both reads <tmp>")
    func nestedRoots() {
        let temporaryInside = MachineRoots(temporary: ["/Users/sam/tmp"], home: ["/Users/sam"])
        #expect(temporaryInside.scrub("/Users/sam/tmp/a /Users/sam/b") == "<tmp>/a <home>/b")
        let homeInside = MachineRoots(temporary: ["/tmp"], home: ["/tmp/sam"])
        #expect(homeInside.scrub("/tmp/sam/a /tmp/b") == "<home>/a <tmp>/b")
        #expect(MachineRoots(temporary: ["/work"], home: ["/work"]).scrub("/work/a") == "<tmp>/a")
    }

    @Test("E114: the run's scratch and the package root are replaced before the home directory holding them")
    func order() {
        let scratch = "/Users/sam/s/td-review-arms/A"
        let run = RunPathScrubber(scratch: scratch, machineRoots: Self.roots)
        let paths = PackagePaths(root: scratch + "/base/workspace", run: run)
        let text = "\(scratch)/base/workspace/Sources/A.swift \(scratch)/home /Users/sam/c"
        #expect(paths.scrub(text) == "Sources/A.swift <run>/home <home>/c")
    }

    @Test("E114: this process's own home directory is a root")
    func processHome() throws {
        let home = try #require(ProcessInfo.processInfo.environment["HOME"])
        #expect(MachineRoots.process.scrub("\(home)/Xcode.app") == "<home>/Xcode.app")
    }

    @Test("E114, NO-2: a cell and an arm's evidence name no home directory, in a location either")
    func evidence() {
        let scrubber = RunPathScrubber(scratch: "/var/T/td-review-arms/A", machineRoots: Self.roots)
        let issue = IssueEvidence(
            location: IssueLocation(path: "\(Self.developer)/S.swiftinterface", line: 3, column: 1),
            message: "in \(Self.developer)", details: ["\(Self.developer)/S.swiftinterface:3:1: note: here"],
            stackFrames: ["\(Self.developer)/usr/lib/libX.dylib"]
        )
        let cell = CellResult(outcome: .crash, issues: [issue], log: "\(Self.developer)/usr/bin/xctest")
        let key = TestKey(module: "T", suitePath: ["T"], name: "t()")
        let result = TestRunResult(key: key, runnerID: "T.T/t()", file: nil, cell: cell)
        let arm = ArmResult(
            arm: .r00, status: .buildFailed, statusDetail: "see /Users/sam/x", tests: [result],
            buildLog: "\(Self.developer)/usr/bin/swiftc", buildDiagnostics: [issue], warnings: ["/Users/sam/w"],
            selectionTests: [result]
        )
        let scrubbed = scrubber.scrub(cell)
        #expect(scrubbed.issues.first?.location
            == IssueLocation(path: "<home>/Xcode-27.3.app/Contents/Developer/S.swiftinterface", line: 3, column: 1))
        #expect(!"\(scrubbed)".contains("sam") && "\(cell)".contains("sam"))
        #expect(!"\(scrubber.scrub(arm))".contains("sam"))
    }

    @Test("E114: with the home directory /root, an XML closing tag keeps its spelling and a path does not")
    func closingTag() {
        let linux = MachineRoots(temporary: ["/tmp"], home: ["/root"])
        let tags = "(\"<root><a/></root>\") is not equal to (\"<tmp></tmp>\")"
        #expect(linux.scrub(tags) == tags)
        #expect(linux.scrub("NSBundle </root/x.app> at /root") == "NSBundle <<home>/x.app> at <home>")
        #expect(Self.roots.scrub("NSBundle </Users/sam> (loaded)") == "NSBundle <<home>> (loaded)")
    }

    @Test("E114: a home directory that is a symbolic link reads <home> through the link and its target")
    func symbolicLink() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appending(path: "td-review-home-\(UUID().uuidString)")
        let target = directory.appending(path: "target"), link = directory.appending(path: "link")
        try manager.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }
        try manager.createSymbolicLink(at: link, withDestinationURL: target)
        let linked = MachineRoots(home: [link.path(percentEncoded: false)])
        let text = [link, target].map { $0.path(percentEncoded: false) + "/a" }.joined(separator: " ")
        #expect(linked.scrub(text) == "<home>/a <home>/a")
    }

    @Test("E114: a package-relative location keeps its spelling, whatever its directories are named")
    func relativeLocation() {
        let linux = MachineRoots(temporary: ["/tmp"], home: ["/root"])
        let scrubber = RunPathScrubber(scratch: "/w/td-review-arms/A", machineRoots: linux)
        let location = IssueLocation(path: "Tests/App (iOS)/root/ATests.swift", line: 1)
        #expect(scrubber.scrub(IssueEvidence(location: location, message: "")).location == location)
    }

    @Test("E114, WL-1: why the linkage was not built names no home directory, though git's message does")
    func linkageReason() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "td-review-home-\(UUID().uuidString)")
            .path(percentEncoded: false)
        try FileManager.default.createDirectory(atPath: home + "/checkout", withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: home) }
        let context = PipelineTimingTests.context(root: home + "/checkout", clock: RunClock { 0 })
        let scrubber = RunPathScrubber(scratch: "/w/td-review-arms/A", machineRoots: MachineRoots(home: [home]))
        let linkage = SwiftMatrixPipeline.linkage(context.request, analysis: context.analysis, scrubber: scrubber)
        guard case .notBuilt(let reason) = linkage.state else {
            Issue.record("the linkage was built from a directory that is no repository")
            return
        }
        #expect(reason.contains("<home>/checkout") && !reason.contains(home))
    }

    @Test("NFR-1, E114: a scrubbed cell's issues are sorted by what they read")
    func sortedAfterScrub() {
        let scrubber = RunPathScrubber(scratch: "/w/td-review-arms/A", machineRoots: Self.roots)
        let issues = ["/Users/sam/a.swift", "/opt/b.swift", "Tests/c.swift"].map {
            IssueEvidence(location: IssueLocation(path: $0, line: 1), message: "m")
        }
        let cell = scrubber.scrub(CellResult(outcome: .error, issues: issues))
        #expect(cell.issues == cell.issues.sorted(by: IssueEvidence.precedes))
        #expect(cell.issues.compactMap(\.location?.path) == ["/opt/b.swift", "<home>/a.swift", "Tests/c.swift"])
    }

    @Test("NO-2, E114: two accounts' crash logs read the same after the scrub and the bound")
    func boundedLogsAgree() {
        let logs = ["sam", "a-much-longer-name"].map { user in
            let paths = PackagePaths(root: "/w", machineRoots: MachineRoots(home: ["/Users/\(user)"]))
            let text = "/Users/\(user)/Xcode.app/usr/bin/xctest " + String(repeating: "f", count: 4_080)
            return CellResult.boundedLog(paths.scrub(text))
        }
        #expect(logs[0] == logs[1])
    }
}
