import TDReviewCore
@testable import TDReviewSwiftProfile

/// E101: a package of Swift Testing tests without processes, for ``CrashAttribution`` tests. Traps crash
/// whenever they run; a pair crashes when both run in one process; a hang is TIMEOUT alone and stops a
/// group; a shrink (#18) finishes alone and stops a group; the tests of a joint hang stop a process that
/// runs them all, and a mute test makes its group write no results (E121). Which tests had started when a
/// run died follows ``Model``. Every call is recorded.
struct AttributionSimulator {
    /// Which tests were running when a group run died or was stopped.
    enum Model {
        /// Every member was running (an async crowd).
        case async
        /// The culprits and the first `width` others in a fixed hash order; nothing else had started.
        case sync(width: Int)
        /// Tests start in key order, `width` at a time, each ending as the next starts: the run dies
        /// when a trap, hang or shrink starts, or a pair's second member starts within the window, with
        /// it and the `width - 1` tests before it running; earlier tests passed, later ones had not started.
        case window(width: Int)
    }

    /// One process the attribution asked for.
    enum Call: Hashable {
        case alone(String)
        case together([String])
    }

    var traps: Set<String> = []
    var pairs: [Set<String>] = []
    var hangs: Set<String> = []
    var shrinks: Set<String> = []
    var jointHangs: [Set<String>] = []
    var mutes: Set<String> = []
    /// Tests that end, passing, before their process is stopped.
    var early: Set<String> = []
    /// Tests that fail when they end.
    var failures: Set<String> = []
    var model = Model.async
    private(set) var calls: [Call] = []

    /// `AppTests.Crowd/tNNN()` for a suite test, `AppTests/<name>` for a free function; a free
    /// function's key sorts after every suite test's (`.` < `/`).
    static func test(_ name: String, suite: Bool = true) -> PendingTest {
        let key = TestKey(module: "AppTests", suitePath: suite ? ["Crowd"] : [], name: name)
        return PendingTest(TestRunResult(
            key: key, runnerID: "\(key.description)/Tests/AppTests/T.swift:1:1", file: "Tests/AppTests/T.swift",
            unresolved: .notStartedWhenProcessDied
        ))
    }

    /// `count` suite tests `t000()`, `t001()`, ….
    static func crowd(_ count: Int) -> [PendingTest] {
        (0..<count).map { test("t" + String(1_000 + $0).dropFirst() + "()") }
    }

    static func name(_ test: PendingTest) -> String {
        test.key.description
    }

    /// FNV-1a: a hash order that does not depend on input order or the process.
    static func hash(_ text: String) -> UInt64 {
        text.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    private func culprits(in names: Set<String>) -> (crash: Set<String>, stop: Set<String>) {
        var crash = traps.intersection(names)
        for pair in pairs where pair.isSubset(of: names) {
            crash.formUnion(pair)
        }
        var stop = hangs.union(shrinks).intersection(names)
        for joint in jointHangs where joint.isSubset(of: names) {
            stop.formUnion(joint)
        }
        return (crash, stop)
    }

    private func running(_ names: Set<String>, culprits: Set<String>) -> Set<String> {
        switch model {
        case .async, .window:
            return names

        case .sync(let width):
            let others = names.subtracting(culprits).sorted { (Self.hash($0), $0) < (Self.hash($1), $1) }
            return culprits.union(others.prefix(width))
        }
    }

    /// ``Model/window(width:)``'s run of `tests`.
    private func windowOutcome(_ tests: [PendingTest], width: Int) -> (pending: [PendingTest], run: TogetherRun) {
        let order = tests.sorted(by: PendingTest.precedes)
        let names = order.map(Self.name)
        for index in names.indices {
            let first = max(0, index - width + 1)
            let window = Set(names[first...index])
            let name = names[index]
            let crashes = traps.contains(name) || pairs.contains { $0.contains(name) && $0.isSubset(of: window) }
            guard crashes || hangs.contains(name) || shrinks.contains(name) else {
                continue
            }
            let results = order.indices.map { position in
                let test = order[position]
                return position < first ? test.result(CellResult(outcome: .pass)) : TestRunResult(
                    key: test.key, runnerID: test.runnerID, file: test.file,
                    unresolved: position <= index ? .startedWhenProcessDied : .notStartedWhenProcessDied
                )
            }
            return (
                results.filter { $0.cell == nil }.map { PendingTest($0) },
                TogetherRun(tests: results, crashed: crashes, stopped: !crashes)
            )
        }
        let passed = order.map { $0.result(CellResult(outcome: .pass)) }
        return ([], TogetherRun(tests: passed, crashed: false, stopped: false))
    }

    /// What one run of `tests` together shows, without recording it: the start run of a scenario.
    func outcome(_ tests: [PendingTest]) -> (pending: [PendingTest], run: TogetherRun) {
        if case .window(let width) = model {
            return windowOutcome(tests, width: width)
        }
        let names = Set(tests.map(Self.name))
        let (crash, stop) = culprits(in: names)
        if !mutes.isDisjoint(with: names) {
            return (tests.map { $0.asRunning() }, TogetherRun(tests: nil, crashed: false, stopped: !stop.isEmpty))
        }
        guard !crash.isEmpty || !stop.isEmpty else {
            let ended = tests.map { test in
                test.result(CellResult(outcome: failures.contains(Self.name(test)) ? .fail(site: .assertion) : .pass))
            }
            return ([], TogetherRun(tests: ended, crashed: false, stopped: false))
        }
        let started = running(names, culprits: crash.isEmpty ? stop : crash)
        let results = tests.map { test in
            crash.isEmpty && early.contains(Self.name(test)) ? test.result(CellResult(outcome: .pass)) : TestRunResult(
                key: test.key, runnerID: test.runnerID, file: test.file,
                unresolved: started.contains(Self.name(test)) ? .startedWhenProcessDied : .notStartedWhenProcessDied
            )
        }
        return (
            results.filter { $0.cell == nil }.map { PendingTest($0) },
            TogetherRun(tests: results, crashed: !crash.isEmpty, stopped: crash.isEmpty)
        )
    }

    mutating func together(_ tests: [PendingTest]) -> TogetherRun {
        calls.append(.together(tests.map(Self.name)))
        return outcome(tests).run
    }

    mutating func alone(_ test: PendingTest) -> AloneRun {
        let name = Self.name(test)
        calls.append(.alone(name))
        if traps.contains(name) {
            return .crashed(CellResult(outcome: .crash))
        }
        if hangs.contains(name) {
            return .timedOut(CellResult(outcome: .timeout))
        }
        return .finished(CellResult(outcome: .pass))
    }

    /// Runs the attribution on `pending` after `first`, with `left` of the `limit` rerun processes
    /// (all of them by default).
    mutating func attribute(
        _ pending: [PendingTest],
        first: TogetherRun,
        limit: Int,
        left: Int? = nil,
        overtime: RerunOvertime = .zero,
        split: ([PendingTest]) -> [[PendingTest]] = { [$0] }
    ) -> ChannelPhase {
        var start = AttributionState(pending, first: first, processLimit: limit, splitAbove: 8, left: left)
        start.overtime = overtime
        return CrashAttribution.attribute(
            start, split: split, alone: { alone($0) }, together: { together($0) }
        )
    }

    /// Starts with one run of `tests` together, then attributes what it left.
    mutating func run(
        _ tests: [PendingTest], limit: Int = 100, left: Int? = nil, overtime: RerunOvertime = .zero
    ) -> ChannelPhase {
        let first = outcome(tests)
        return attribute(first.pending, first: first.run, limit: limit, left: left, overtime: overtime)
    }

    var aloneCalls: Int { calls.filter { if case .alone = $0 { true } else { false } }.count }

    /// Half, pool and other group runs.
    var togetherCalls: Int { calls.count - aloneCalls }
}
