import Foundation
import Synchronization
@testable import TDReviewCore
import Testing

/// NFR-1, NFR-15, SM-8 (E94): the timing block. It is the one part of a report that differs between
/// runs, so every renderer prints it last and apart (the text and the comment after everything
/// else, the JSON as its own top-level `timing` object), absent when nothing was measured; with
/// it taken out, a timed report reads byte for byte as the untimed one.
@Suite("Run timing block: per-arm phases, head build+test and the multiplier (NFR-1, NFR-15, SM-8, E94)")
struct RunTimingTests {
    @Test("SM-8: head build+test is R11's resolution, first build and own test run, nothing else")
    func headBuildTest() {
        let r11 = TimingFixture.r11
        #expect(r11.buildAndTestSeconds == 73.5)
        #expect(r11.seconds == 87)
        let timing = TimingFixture.timing
        #expect(timing.arms.map(\.arm) == [.r00, .r01, .r10, .r11])
        #expect(timing.headBuildTestSeconds == 73.5)
        #expect(abs((timing.multiplier ?? 0) - 250 / 73.5) < 1e-9)
        let accounted = 1.2 + 0.3 + timing.arms.reduce(0) { $0 + $1.seconds }
        #expect(abs(timing.otherSeconds - (250 - accounted)) < 1e-9)
    }

    @Test("SM-8: no multiplier without a head build+test, or with a zero one")
    func noMultiplier() {
        var timing = TimingFixture.timing
        timing.headBuildTestSeconds = nil
        #expect(timing.multiplier == nil)
        timing.headBuildTestSeconds = 0
        #expect(timing.multiplier == nil)
    }

    @Test("The text block: one line per arm in arm order, the phases that ran, the totals and the multiplier")
    func textLines() {
        let lines = TimingRenderer.lines(TimingFixture.timing)
        #expect(lines == [
            TimingRenderer.heading,
            "  R00 94.8 s: export 0.4 s, build 80.1 s (3 builds), swift-testing 10.2 s (1 run), xctest 4.1 s (1 run)",
            "  R01 22.3 s: swap 0.3 s (1 swap), build 20.0 s (4 builds, 1 repair round), swift-testing 2.0 s (1 run)",
            "  R10 0.0 s: nothing ran",
            "  R11 87.0 s: export 0.5 s, resolution 1.5 s, build 60.0 s (3 builds), swift-testing 9.0 s (1 run), "
                + "xctest 3.0 s (1 run), swift-testing selection 2.0 s (1 run), rebuild after swap 8.0 s (2 builds), "
                + "EX-9 reruns 1.0 s (1 process), EX-5 repeats 2.0 s (2 processes)",
            "  classification 1.2 s, findings 0.3 s, other 44.4 s",
            "  total 250.0 s",
            "  head build+test 73.5 s (R11's resolution, first build and own test run, in a fresh build directory; "
                + "NFR-15, SM-8)",
            "  multiplier 3.40× (total ÷ head build+test, SM-8)",
        ])
    }

    @Test("A head that did not build and run its tests has no head build+test and no multiplier")
    func notMeasured() {
        var timing = TimingFixture.timing
        timing.headBuildTestSeconds = nil
        let lines = TimingRenderer.lines(timing)
        #expect(lines.contains("  head build+test: not measured, since R11 did not build and run its tests (SM-8)"))
        #expect(!lines.contains { $0.contains("multiplier") })
    }

    @Test("NFR-1: the text report prints the block last; without it the report is byte-identical to the untimed one")
    func textApart() throws {
        let plain = try DocumentFixture.report()
        var noFindings = plain
        noFindings.findings = nil
        noFindings.linkage = nil
        for report in [plain, noFindings] {
            let untimed = MatrixRenderer.text(report, all: false, fullProvenance: true)
            let timed = MatrixRenderer.text(TimingFixture.timed(report), all: false, fullProvenance: true)
            #expect(!untimed.contains(TimingRenderer.heading))
            let block = TimingRenderer.lines(TimingFixture.timing).joined(separator: "\n")
            #expect(timed == untimed + "\n" + block + "\n")
            // Byte-identity across runs compares everything except the timing block.
            #expect(TimingStrip.text(timed) == untimed)
        }
    }

    @Test("E136: without --provenance the report ends with the total, and is byte-identical without it")
    func shortText() throws {
        let report = try DocumentFixture.report()
        let untimed = MatrixRenderer.text(report, all: false)
        let timed = MatrixRenderer.text(TimingFixture.timed(report), all: false)
        #expect(timed == untimed + "\nTime, which differs from run to run: 250.0 s\n")
        #expect(TimingStrip.text(timed) == untimed)
    }

    @Test("NFR-1: the Markdown comment ends with the block in <details>; without it the comment is unchanged")
    func markdownApart() throws {
        let report = try DocumentFixture.report()
        let untimed = MarkdownComment.render(report)
        let timed = MarkdownComment.render(TimingFixture.timed(report))
        #expect(!untimed.contains("<summary>Timing</summary>"))
        let fenced = MarkdownText.fenced(TimingRenderer.lines(TimingFixture.timing).map(MarkdownProvenance.unindented))
        let block = ["<details><summary>Timing</summary>", ""] + fenced + ["", "</details>"]
        #expect(timed == String(untimed.dropLast()) + "\n\n" + block.joined(separator: "\n") + "\n")
        #expect(TimingStrip.markdown(timed) == untimed)
    }

    @Test("RP-5: the JSON writes timing as a top-level object, rounded, and leaves it out when not measured")
    func json() throws {
        let report = try DocumentFixture.report()
        let untimed = try MatrixRenderer.json(report)
        let timed = try MatrixRenderer.json(TimingFixture.timed(report))
        let plain = try PRReportDocumentTests.json(untimed)
        #expect(plain["timing"] == nil)
        let document = try PRReportDocumentTests.json(timed)
        #expect(document["schema_version"] as? String == "1.12")
        let timing = try #require(document["timing"] as? [String: Any])
        #expect(timing["total_seconds"] as? Double == 250)
        #expect(timing["head_build_test_seconds"] as? Double == 73.5)
        #expect(timing["multiplier"] as? Double == 3.4)
        let arms = try #require(timing["arms"] as? [[String: Any]])
        #expect(arms.compactMap { $0["arm"] as? String } == ["R00", "R01", "R10", "R11"])
        let build = try #require(arms.first?["build"] as? [String: Any])
        #expect(build["seconds"] as? Double == 80.123)
        #expect(build["times"] as? Int == 3)
        let tests = try #require(arms.last?["tests"] as? [[String: Any]])
        #expect(tests.compactMap { $0["channel"] as? String } == ["swift-testing", "xctest"])
        // Byte-identity across runs compares everything except the timing object.
        #expect(try TimingStrip.json(timed) == TimingStrip.json(untimed))
        #expect(try SchemaValidator.standard().errors(in: timed).isEmpty)
    }

    @Test("E94: the timing object is the document's last top-level member, as sorted keys write it")
    func timingLast() throws {
        let data = try MatrixRenderer.json(TimingFixture.timed(try DocumentFixture.report()))
        let text = try #require(String(bytes: data, encoding: .utf8))
        let topLevel = text.split(separator: "\n").filter { $0.hasPrefix("  \"") }
        #expect(topLevel.last?.hasPrefix("  \"timing\" : {") == true)
    }

    @Test("FI-9: the block carries no deny-listed wording, measured or not")
    func denyList() {
        var unmeasured = TimingFixture.timing
        unmeasured.headBuildTestSeconds = nil
        let lines = TimingRenderer.lines(TimingFixture.timing) + TimingRenderer.lines(unmeasured)
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }

    /// Two hand-set clock readings: `now` the continuous clock, `awake` the suspending one.
    final class Readings: Sendable {
        let now = Mutex(0.0)
        let awake = Mutex(0.0)

        var clock: RunClock {
            RunClock(now: { [self] in now.withLock { $0 } }, awake: { [self] in awake.withLock { $0 } })
        }

        func advance(now continuous: Double, awake suspending: Double) {
            now.withLock { $0 += continuous }
            awake.withLock { $0 += suspending }
        }
    }

    @Test("E95: the run slept for what the continuous clock advanced beyond the suspending one, past a second")
    func suspended() {
        let readings = Readings()
        let clock = readings.clock
        let mark = clock.mark()
        readings.advance(now: 40, awake: 39.5)
        #expect(clock.suspendedSeconds(since: mark) == nil, "within the threshold")
        readings.advance(now: 723, awake: 0)
        #expect(clock.suspendedSeconds(since: mark) == 723.5)
        #expect(clock.elapsed(since: mark.now) == 763)
        // A clock without an awake reading (the tests' tickers) never reports a sleep.
        let ticker = RunClock { 5 }
        #expect(ticker.suspendedSeconds(since: ticker.mark()) == nil)
    }

    @Test("E95: a run that slept says so after the total, in the text, the comment and the JSON")
    func suspendedBlock() throws {
        var timing = TimingFixture.timing
        timing.suspendedSeconds = 723.4567
        let lines = TimingRenderer.lines(timing)
        let total = try #require(lines.firstIndex(of: "  total 250.0 s"))
        #expect(lines[total + 1] == "  asleep 723.5 s of the total: the machine slept during the run, and the phases "
            + "running then count it; the watchdog does not (SW-20, E95)")
        #expect(!TimingRenderer.lines(TimingFixture.timing).contains { $0.contains("asleep") })
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })

        let report = try DocumentFixture.report()
        let timed = TimingFixture.timed(report, timing)
        #expect(MarkdownComment.render(timed).contains("asleep 723.5 s of the total"))
        let whole = MatrixRenderer.text(timed, all: false, fullProvenance: true)
        #expect(whole.contains("asleep 723.5 s of the total"))
        #expect(TimingStrip.text(whole) == MatrixRenderer.text(report, all: false, fullProvenance: true))
        let data = try MatrixRenderer.json(timed)
        let document = try #require(try PRReportDocumentTests.json(data)["timing"] as? [String: Any])
        #expect(document["suspended_seconds"] as? Double == 723.457)
        #expect(try SchemaValidator.standard().errors(in: data).isEmpty)
        let awakeData = try MatrixRenderer.json(TimingFixture.timed(report))
        let awake = try #require(try PRReportDocumentTests.json(awakeData)["timing"] as? [String: Any])
        #expect(awake["suspended_seconds"] == nil)
    }

    @Test("A phase adds seconds and runs, never a negative duration")
    func phaseTime() {
        var phase = PhaseTime()
        #expect(phase.isEmpty)
        phase.add(2.5)
        phase.add(-1, times: 0)
        #expect(phase == PhaseTime(seconds: 2.5, times: 1))
        #expect(phase + PhaseTime(seconds: 1, times: 2) == PhaseTime(seconds: 3.5, times: 3))
    }
}
