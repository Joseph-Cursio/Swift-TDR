import Foundation
@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E124: what counts as a sign of another swift-testing, and what may be a crash instead (E101).
@Suite("E124: only a sign of another swift-testing keeps a run from EX-9's reruns")
struct OwnTestingEvidenceTests {
    @Test("A line a killed process broke sends the run to EX-9, beside a refusal too (E101)")
    func brokenLineBesideRefusal() throws {
        let settled = try OwnTestingRun.settle(["PlainTests"]) { directory in
            let whole = try OwnTestingCaptures.invocation("mixed-6.3.2", in: directory)
            var lines = try String(contentsOfFile: whole.channelFile, encoding: .utf8)
                .split(separator: "\n").map(String.init)
            let ended = try #require(lines.firstIndex { $0.contains("testEnded") })
            // plain()'s process died while it wrote; the next process's line follows on the same one.
            lines[ended] = lines[ended].prefix(60) + lines.remove(at: ended + 1)
            let console = try String(contentsOfFile: whole.logPath, encoding: .utf8)
            return try OwnTestingCaptures.invocation(
                stream: lines.joined(separator: "\n") + "\n", console: console, exit: 1, in: directory
            )
        }
        #expect(settled.cells == ["plain()": .crash])
        #expect(settled.processes == 1)
    }

    @Test("Limit: 0.10 beside an XCTest target leaves no sign, so its tests have no result")
    func silentBesideXCTest() throws {
        let settled = try OwnTestingRun.capture("own-0.10.0", ["OwnTests", "OldTests"])
        #expect(settled.cells.isEmpty)
        #expect(settled.processes == 0)
        #expect(settled.warnings.isEmpty)
    }

    @Test("The refusal counts only as a line of its own, from a run that failed")
    func refusalLine() throws {
        let line = "Event stream version 6.4 is experimental. Use it.\n"
        let succeeded = try OwnTestingRun.settle(["OwnTests"]) { directory in
            let read = try OwnTestingCaptures.invocation("own-0.10.0", in: directory)
            let stream = try String(contentsOfFile: read.channelFile, encoding: .utf8)
            return try OwnTestingCaptures.invocation(stream: stream, console: line, exit: 0, in: directory)
        }
        #expect(succeeded.cells.isEmpty)
        #expect(succeeded.warnings.isEmpty)
        let quoted = try OwnTestingRun.settle(["OwnTests"]) {
            try OwnTestingCaptures.invocation(stream: nil, console: "note: " + line, exit: 1, in: $0)
        }
        #expect(quoted.processes == 2)
        let other = try OwnTestingRun.settle(["OwnTests"]) { directory in
            let console = "Event stream version 7.0 is experimental.\n"
            return try OwnTestingCaptures.invocation(stream: nil, console: console, exit: 1, in: directory)
        }
        #expect(other.processes == 2)
        let versions = try OwnTestingRun.settle(["OwnTests"]) { directory in
            let read = try OwnTestingCaptures.invocation("own-0.99.0", in: directory)
            let stream = try String(contentsOfFile: read.channelFile, encoding: .utf8)
            return try OwnTestingCaptures.invocation(stream: stream, console: line, exit: 1, in: directory)
        }
        #expect(versions.cells["passes()"] == .infra(raw: OwnTestingRun.anotherVersion))
    }

    @Test("A stopped run without a stream is rerun, however it ended")
    func stoppedWithoutStream() throws {
        let settled = try OwnTestingRun.settle(["OwnTests"]) {
            try OwnTestingCaptures.invocation(stream: nil, console: "", exit: 0, in: $0, timedOut: true)
        }
        #expect(settled.processes == 2)
    }

    @Test("Every other version is named, and a run whose tests were all read has no warning")
    func warningWords() throws {
        let two = try OwnTestingRun.settle(["OwnTests"]) { directory in
            let read = try OwnTestingCaptures.invocation("own-0.99.0", in: directory)
            let stream = try String(contentsOfFile: read.channelFile, encoding: .utf8)
            let more = #"{"version":"6.3.0","kind":"x"}"# + "\n"
            return try OwnTestingCaptures.invocation(stream: stream + more, console: "", exit: 1, in: directory)
        }
        #expect(two.warnings.count == 1 && two.warnings[0].contains("wrote event stream version 0, 6.3.0 ("))
        let one = "1 Swift Testing test has no result TD-Review can read, so it reads INFRA: r"
        #expect(UnreadStream.warning(1, reason: "r") == one)
        let plain = try OwnTestingRun.capture("mixed-6.3.2", ["PlainTests"])
        #expect(plain.cells == ["plain()": .pass])
        #expect(plain.warnings.isEmpty)
    }
}
