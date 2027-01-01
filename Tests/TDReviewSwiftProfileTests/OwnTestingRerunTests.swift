import Foundation
@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E124 after a stop or beside a crash: tests that the first run did not name wait for EX-9's reruns, and those show
/// why they have no result.
@Suite("E124: a rerun whose results TD-Review cannot read settles its tests")
struct OwnTestingRerunTests {
    private static let infra = Outcome.infra(raw: OwnTestingRun.anotherVersion)
    private static let refused = Outcome.infra(raw: OwnTestingRun.refused)
    private static let own = ["passes()": infra, "fails()": infra]

    @Test("A stopped run named only another target: this one's tests take one rerun, and none reads CRASH")
    func ownTargetNotStarted() throws {
        for exit: Int32 in [0, 1] {
            let hung = OwnTestingStream([.own(.hung, module: "HungTests")], exit: exit, stopped: true)
            let found = try OwnTestingReruns.settle(["OwnTests"], hung) { _ in
                OwnTestingStream([.own(.ended)], exit: 1)
            }
            #expect(found.cells == Self.own)
            #expect(found.processes == 1)
        }
    }

    @Test("A readable target hung: it is rerun alone, and the own target's tests together")
    func readableTargetHung() throws {
        let hung = OwnTestingStream([.plain(.hung)], stopped: true)
        let found = try OwnTestingReruns.settle(["OwnTests", "PlainTests"], hung) { names in
            names == ["plain()"] ? OwnTestingStream([.plain(.ended)])
                : OwnTestingStream([.own(.ended), .plain(.ended)], exit: 1)
        }
        #expect(found.cells == Self.own.merging(["plain()": .pass]) { $1 })
        #expect(found.processes == 2)
    }

    @Test("After a stop, a refusal is not taken for the reason of a readable target that had not started")
    func readableTargetNotStarted() throws {
        for read in [[OwnTestingStream.Process.empty], []] {
            let first = OwnTestingStream(read, exit: 1, stopped: true, refuses: true)
            let found = try OwnTestingReruns.settle(["OwnTests", "PlainTests"], first) { _ in
                OwnTestingStream([.plain(.ended)], exit: 1, refuses: true)
            }
            #expect(found.cells == ["passes()": Self.refused, "fails()": Self.refused, "plain()": .pass])
            #expect(found.processes == 1)
        }
    }

    @Test("A rerun stopped in one own target leaves the tests of the next waiting, not suspects")
    func rerunStopped() throws {
        let hung = OwnTestingStream([.own(.hung, module: "HungTests")], stopped: true)
        let found = try OwnTestingReruns.settle(["OwnTests", "PlainTests"], hung) { names in
            names.count > 1 ? OwnTestingStream([.own(.hung)], stopped: true) : OwnTestingStream([.plain(.ended)])
        }
        let reason = OwnTestingRun.anotherVersion
            + "; the watchdog stopped the run before such a target's tests had ended"
        #expect(found.cells == ["passes()": .infra(raw: reason), "fails()": .infra(raw: reason), "plain()": .pass])
        #expect(found.processes == 2)
        #expect(found.alone == 0)
    }

    @Test("Beside a failing own target, a silent one is rerun together: compiled out, it reads NOT-RUN")
    func compiledOut() throws {
        // PlainTests stands for a second target of the package's own library; its process lists no test.
        let first = OwnTestingStream([.own(.ended), .own(.empty)], exit: 1)
        for processes in [[OwnTestingStream.Process.own(.empty)], [.own(.empty), .empty]] {
            let found = try OwnTestingReruns.settle(["OwnTests", "PlainTests"], first) { _ in
                OwnTestingStream(processes)
            }
            #expect(found.cells == Self.own.merging(["plain()": .notRun]) { $1 })
            #expect(found.processes == 1)
        }
    }

    @Test("One that died before it listed reads CRASH, beside an empty run of the own library too")
    func diedBeforeListing() throws {
        let first = OwnTestingStream([.own(.ended), .own(.empty)], exit: 1)
        let found = try OwnTestingReruns.settle(["OwnTests", "PlainTests"], first) { _ in
            OwnTestingStream([.own(.empty)], exit: 1)
        }
        #expect(found.cells == Self.own.merging(["plain()": .crash]) { $1 })
        #expect(found.processes == 2)
    }

    @Test("Alone, a failing test of such a target reads INFRA, one that hangs TIMEOUT, and a readable one its own")
    func aloneRuns() throws {
        try OwnTestingCaptures.withDirectory { directory in
            let runner = try OwnTestingCaptures.runner(targets: ["OwnTests", "PlainTests"], in: directory)
            let tests = runner.entries(SwiftArmRunner.swiftTesting).map(PendingTest.init)
            let fails = try #require(tests.first { $0.key.name == "fails()" })
            var plain = try #require(tests.first { $0.key.name == "plain()" })
            func alone(_ test: PendingTest, _ stream: OwnTestingStream) throws -> Outcome {
                runner.aloneRun(runner.swiftTestingRun(of: try stream.invocation(in: directory)), of: test).cell.outcome
            }
            let ended = OwnTestingStream([.own(.ended), .plain(.ended)], exit: 1)
            #expect(try alone(fails, ended) == Self.infra)
            #expect(try alone(plain, ended) == .pass)
            #expect(try alone(fails, OwnTestingStream([.own(.hung)], stopped: true)) == .timeout)
            #expect(try alone(plain, OwnTestingStream([.own(.empty)])) == .notRun)
            // A target that a readable process listed is read as ever, and a stopped run shows no compiled-out test.
            var renamed = OwnTestingStream([.own(.empty), .plain(.ended)])
            renamed.renames["plain()"] = "other()"
            #expect(try alone(plain, renamed) == .unattributed)
            let stopped = OwnTestingStream([.own(.empty)], exit: 0, stopped: true)
            let cut = TogetherRun(runner.swiftTestingRun(of: try stopped.invocation(in: directory)))
            #expect(!cut.compiledOut()(plain))
            // A refusal explains a target never read, not one that an earlier run listed.
            let refusal = OwnTestingStream([.empty], exit: 1, refuses: true)
            #expect(try alone(plain, refusal) == Self.refused)
            plain.wasRead = true
            #expect(try alone(plain, refusal) == .crash)
            // Records of another version name their target, whatever an earlier CRASH cell suggested.
            var crashed = fails
            crashed.wasRead = true
            #expect(try alone(crashed, ended) == Self.infra)
        }
    }

    @Test("A test that a rerun listed is not put down to a refusal when it then dies before it lists")
    func readInRerun() throws {
        // Another target hung, so PlainTests had not started.
        let first = OwnTestingStream([.empty], stopped: true, refuses: true)
        var runs = 0
        let found = try OwnTestingReruns.settle(["PlainTests"], first) { _ in
            defer { runs += 1 }
            return runs == 0 ? OwnTestingStream([.plain(.hung)], exit: 1, refuses: true)
                : OwnTestingStream([.empty], exit: 1, refuses: true)
        }
        #expect(found.cells == ["plain()": .crash])
        #expect(found.alone == 1)
    }

    @Test("A test that a run read is known as such; a TIMEOUT needs no stream")
    func wasRead() throws {
        let key = TestKey(module: "M", suitePath: [], name: "t()")
        let pass = TestRunResult(key: key, runnerID: "M.t()", file: nil, cell: CellResult(outcome: .pass))
        let timeout = TestRunResult(key: key, runnerID: "M.t()", file: nil, cell: CellResult(outcome: .timeout))
        #expect(PendingTest(pass).wasRead)
        #expect(!PendingTest(timeout).wasRead)
    }

    @Test("Beside a refusal, a target that a process listed even in part is not the refusing one")
    func listedTarget() throws {
        try OwnTestingCaptures.withDirectory { directory in
            let runner = try OwnTestingCaptures.runner(targets: ["OwnTests", "PlainTests"], in: directory)
            for state in [OwnTestingStream.State.ended, .listing] {
                var stream = OwnTestingStream([.plain(state)], exit: 1, refuses: true)
                stream.renames["plain()"] = "other()"
                let run = runner.swiftTestingRun(of: try stream.invocation(in: directory))
                let settled = runner.settled(run, candidates: runner.entries(SwiftArmRunner.swiftTesting)).phase
                let refusing = settled.tests.filter { $0.cell?.outcome == Self.refused }
                #expect(Set(refusing.map(\.key.name)) == ["passes()", "fails()"])
            }
        }
    }

    @Test("Tests that ended unread in both halves of a stopped group are not searched for a joint hang (E121)")
    func noJointHangSearch() throws {
        try OwnTestingCaptures.withDirectory { directory in
            let runner = try OwnTestingCaptures.runner(targets: ["OwnTests"], in: directory)
            let entry = try #require(runner.entries(SwiftArmRunner.swiftTesting).first)
            let tests = (0..<10).map { index in
                var test = PendingTest(entry)
                (test.key.name, test.runnerID, test.running) = ("t\(index)()", "OwnTests.t\(index)()", true)
                return test
            }
            var start = AttributionState(
                tests, first: TogetherRun(tests: nil, crashed: false, stopped: true), processLimit: 8, splitAbove: 8
            )
            start.overtime = RerunOvertime(processes: 300, stops: 10)
            // A library too old to write a stream: the run succeeds without one.
            let quiet = try OwnTestingCaptures.invocation(stream: nil, console: "", exit: 0, in: directory)
            let silent = TogetherRun(runner.swiftTestingRun(of: quiet))
            // One that writes version 0, beside a readable process without a test.
            let beside = try OwnTestingStream([.own(.ended), .empty]).invocation(in: directory)
            let other = TogetherRun(runner.swiftTestingRun(of: beside))
            for (answer, reason) in [(silent, OwnTestingRun.silent), (other, OwnTestingRun.anotherVersion)] {
                let phase = CrashAttribution.attribute(
                    start, split: { [$0] }, alone: { _ in .finished(nil) }, together: { _ in answer }
                )
                #expect(phase.rerunProcesses == 2)
                #expect(phase.tests.allSatisfy { $0.cell?.outcome == .infra(raw: reason) })
                #expect(phase.warnings == [CrashAttribution.stopNotReproducedWarning(10, blind: true)])
            }
        }
    }

    @Test("A selection in two batches warns once, with the count of both (EX-2)")
    func oneWarning() throws {
        try OwnTestingCaptures.withDirectory { directory in
            var runner = try OwnTestingCaptures.runner(targets: ["OwnTests"], in: directory)
            let run = runner.swiftTestingRun(
                of: try OwnTestingStream([.own(.ended)], exit: 1).invocation(in: directory)
            )
            let batches = runner.entries(SwiftArmRunner.swiftTesting).map { entry in
                runner.settleSwiftTesting(run, candidates: [entry])
            }
            #expect(batches.map(\.tests.count) == [1, 1])
            let warning = OwnTestingRun.warning("2 Swift Testing tests have", OwnTestingRun.anotherVersion)
            #expect(SwiftArmRunner.combined(batches).warnings == [warning])
        }
    }
}
