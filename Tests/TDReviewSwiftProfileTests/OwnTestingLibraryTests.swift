import Foundation
@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E124: a test target built with a swift-testing of the package's own writes no event stream TD-Review reads. That is
/// no crash, so nothing is rerun: its tests read INFRA with the reason, and other targets keep their results.
@Suite("E124: a package's own swift-testing, whose results TD-Review cannot read, causes no rerun")
struct OwnTestingLibraryTests {
    @Test("Version 0 beside an XCTest target's empty run", arguments: ["own-0.12.0", "own-0.99.0", "own-6.2.4"])
    func otherVersion(name: String) throws {
        let settled = try OwnTestingRun.capture(name, ["OwnTests", "OldTests"])
        let infra = Outcome.infra(raw: OwnTestingRun.anotherVersion)
        #expect(settled.cells == ["passes()": infra, "fails()": infra])
        #expect(settled.processes == 0)
        #expect(settled.crash == nil)
        #expect(settled.warnings == [OwnTestingRun.warning("2 Swift Testing tests have", OwnTestingRun.anotherVersion)])
    }

    @Test("Version 0 on every line, as LiveAudioServer #5's stream")
    func onlyOtherVersion() throws {
        let settled = try OwnTestingRun.settle(["OwnTests"]) { directory in
            var invocation = try OwnTestingCaptures.invocation("own-0.99.0", in: directory)
            let lines = try String(contentsOfFile: invocation.channelFile, encoding: .utf8).split(separator: "\n")
            let own = lines.filter { $0.hasSuffix("\"version\":0}") }
            try #require(own.count == 12)
            invocation = try OwnTestingCaptures.invocation(
                stream: own.joined(separator: "\n") + "\n", console: "", exit: 1, in: directory
            )
            return invocation
        }
        let infra = Outcome.infra(raw: OwnTestingRun.anotherVersion)
        #expect(settled.cells == ["passes()": infra, "fails()": infra])
        #expect(settled.processes == 0)
    }

    @Test("A target of the toolchain's swift-testing keeps its results", arguments: ["mixed-0.99.0", "mixed-6.3.2"])
    func mixed(name: String) throws {
        let settled = try OwnTestingRun.capture(name, ["OwnTests", "PlainTests", "OldTests"])
        let infra = Outcome.infra(raw: name == "mixed-6.3.2" ? OwnTestingRun.refused : OwnTestingRun.anotherVersion)
        #expect(settled.cells == ["passes()": infra, "fails()": infra, "plain()": .pass])
        #expect(settled.processes == 0)
    }

    @Test("A crash in a target TD-Review can read is still rerun, beside one it cannot")
    func crashBesideOwnLibrary() throws {
        let settled = try OwnTestingRun.settle(["OwnTests", "PlainTests"]) { directory in
            let read = try OwnTestingCaptures.invocation("mixed-0.99.0", in: directory)
            let lines = try String(contentsOfFile: read.channelFile, encoding: .utf8).split(separator: "\n")
            // PlainTests' process dies with plain() running.
            let kept = lines.filter { line in
                line.hasSuffix("\"version\":0}") || !(line.contains("testEnded") || line.contains("runEnded"))
            }
            try #require(kept.count < lines.count)
            return try OwnTestingCaptures.invocation(
                stream: kept.joined(separator: "\n") + "\n", console: "", exit: 1, in: directory
            )
        }
        let infra = Outcome.infra(raw: OwnTestingRun.anotherVersion)
        #expect(settled.cells == ["passes()": infra, "fails()": infra, "plain()": .crash])
        #expect(settled.processes == 1)
    }

    @Test("A readable target that died before it listed its tests is not taken for the package's own")
    func deathBesideOwnLibrary() throws {
        let infra = Outcome.infra(raw: OwnTestingRun.anotherVersion)
        // Another readable process (OldTests' empty one) wrote: no result, as in a package of one library.
        let beside = try OwnTestingRun.settle(["OwnTests", "PlainTests"]) { directory in
            var plainRuns = 0
            return try OwnTestingCaptures.cut("mixed-0.99.0", exit: 1, timedOut: false, in: directory) { line in
                if line.has("runStarted"), !line.isOwn { plainRuns += 1 }
                return line.isPlain || !line.isOwn && plainRuns == 1
            }
        }
        #expect(beside.cells == ["passes()": infra, "fails()": infra])
        // No readable process wrote: it may have crashed, so it is rerun, first in the pool and then alone (E101).
        let nothing = try OwnTestingRun.settle(["OwnTests", "PlainTests"]) { directory in
            try OwnTestingCaptures.cut("mixed-0.99.0", exit: 1, timedOut: false, in: directory) { !$0.isOwn }
        }
        #expect(nothing.cells == ["passes()": infra, "fails()": infra, "plain()": .crash])
        #expect(nothing.processes == 2)
        #expect(nothing.warnings.contains(SwiftArmRunner.noResults(besideUnread: 1)))
        #expect(!nothing.warnings.contains(SwiftArmRunner.noSwiftTestingResults))
    }

    @Test("A test compiled out of a readable target has no result, not INFRA")
    func compiledOutBesideOwnLibrary() throws {
        let infra = Outcome.infra(raw: OwnTestingRun.anotherVersion)
        let settled = try OwnTestingRun.settle(["OwnTests", "PlainTests"]) { directory in
            try OwnTestingCaptures.cut("mixed-0.99.0", exit: 1, timedOut: false, in: directory) { $0.isPlain }
        }
        #expect(settled.cells == ["passes()": infra, "fails()": infra])
        #expect(settled.processes == 0)
        // A selection of only that test: the own target's process still writes an empty run (EX-2).
        for lost in [false, true] {
            let selected = try OwnTestingRun.settle(["PlainTests"]) { directory in
                try OwnTestingCaptures.cut("mixed-0.99.0", exit: 0, timedOut: false, in: directory) { line in
                    line.isPlain || line.has("function", "suite", "testStarted", "testEnded", "issueRecorded")
                        || lost && !line.isOwn
                }
            }
            #expect(selected.cells.isEmpty)
            #expect(selected.processes == 0)
            #expect(selected.warnings.isEmpty)
        }
    }

    @Test("A process of the own target that died or was stopped is said so", arguments: [false, true])
    func ownProcessEndedEarly(timedOut: Bool) throws {
        let settled = try OwnTestingRun.settle(["OwnTests", "PlainTests"]) { directory in
            try OwnTestingCaptures.cut("mixed-0.99.0", exit: 1, timedOut: timedOut, in: directory) {
                $0.isOwn && $0.has("testEnded", "runEnded")
            }
        }
        let end = timedOut
            ? "; the watchdog stopped the run before such a target's tests had ended"
            : "; a process of such a target died before its tests had ended"
        let infra = Outcome.infra(raw: OwnTestingRun.anotherVersion + end)
        #expect(settled.cells == ["passes()": infra, "fails()": infra, "plain()": .pass])
        #expect(settled.processes == 0)
        let reason = OwnTestingRun.anotherVersion + end
        #expect(settled.warnings == [OwnTestingRun.warning("2 Swift Testing tests have", reason)])
    }

    @Test("Another version's record of another shape is named by its version, not called malformed")
    func otherShape() throws {
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: nil, locator: nil)
        let unread = UnreadRecords(versions: ["7.0.0"], modules: nil, endedEarly: false)
        #expect(throws: StreamFormatError.versionMismatch(expected: "6.4", found: unread, line: 1)) {
            try reader.read(Data("{\"version\":\"7.0.0\",\"record\":[1]}\n".utf8))
        }
    }

    @Test("swift-testing 6.3 refuses version 6.4 and runs nothing: INFRA, not CRASH or NOT-RUN")
    func refusedVersion() throws {
        let infra = Outcome.infra(raw: OwnTestingRun.refused)
        let beside = try OwnTestingRun.capture("own-6.3.2", ["OwnTests", "OldTests"])
        let alone = try OwnTestingRun.settle(["OwnTests"]) { directory in
            let console = "Event stream version 6.4 is experimental. "
                + "Use --experimental-event-stream-version to enable it.\n"
            return try OwnTestingCaptures.invocation(stream: nil, console: console, exit: 1, in: directory)
        }
        for settled in [beside, alone] {
            #expect(settled.cells == ["passes()": infra, "fails()": infra])
            #expect(settled.processes == 0)
            #expect(settled.warnings == [OwnTestingRun.warning("2 Swift Testing tests have", OwnTestingRun.refused)])
        }
    }

    @Test("swift-testing 0.10 writes no stream: a run that succeeded without one is not rerun")
    func noStream() throws {
        let settled = try OwnTestingRun.settle(["OwnTests"]) {
            try OwnTestingCaptures.invocation(stream: nil, console: "", exit: 0, in: $0)
        }
        let infra = Outcome.infra(raw: OwnTestingRun.silent)
        #expect(settled.cells == ["passes()": infra, "fails()": infra])
        #expect(settled.warnings == [OwnTestingRun.warning("2 Swift Testing tests have", OwnTestingRun.silent)])
        #expect(settled.processes == 0)
    }

    @Test("A run that failed without a stream, or with a broken line, may have crashed: its tests are rerun (E101)")
    func crashesAreStillRerun() throws {
        for stream in [nil, "not a record\n{}\n"] {
            let settled = try OwnTestingRun.settle(["OwnTests"]) {
                try OwnTestingCaptures.invocation(stream: stream, console: "", exit: 1, in: $0)
            }
            #expect(settled.processes == 2)
            #expect(settled.cells == ["passes()": .crash, "fails()": .crash])
            #expect(settled.warnings.contains(SwiftArmRunner.noSwiftTestingResults))
        }
    }

    @Test("A test that prints the refusal does not turn a run that read well into INFRA")
    func printedRefusal() throws {
        let settled = try OwnTestingRun.settle(["PlainTests"]) { directory in
            let read = try OwnTestingCaptures.invocation("mixed-0.99.0", in: directory)
            let lines = try String(contentsOfFile: read.channelFile, encoding: .utf8).split(separator: "\n")
            let plain = lines.filter { !$0.hasSuffix("\"version\":0}") }.joined(separator: "\n") + "\n"
            let console = "Event stream version 6.4 is experimental. Use it.\n"
            return try OwnTestingCaptures.invocation(stream: plain, console: console, exit: 0, in: directory)
        }
        #expect(settled.cells == ["plain()": .pass])
        #expect(settled.warnings.isEmpty)
    }
}
