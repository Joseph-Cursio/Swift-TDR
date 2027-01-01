import Foundation
@testable import TDReviewCore
import Testing

/// SW-20, E16, E95: the watchdog's deadlines are read from a clock that stops while the machine
/// sleeps. A sleep freezes the test processes with the machine, so on wake they have not been
/// silent for the time it slept, and the watchdog must not kill them as stalled.
@Suite("Watchdog: inactivity on a clock that stops while the machine sleeps (SW-20, E95)")
struct WatchdogTests {
    @Test("Activity within the timeout keeps the watchdog quiet; silence past it kills the descendants once")
    func timeout() {
        var watchdog = Watchdog(timeout: 120, gracePeriod: 30, scanInterval: 1, start: 0)
        let early = watchdog.action(at: 100)
        watchdog.activity(at: 100)
        let quiet = watchdog.action(at: 220)
        let firedBefore = watchdog.fired
        let later = [220.5, 230, 250.5, 251, 252].map { watchdog.action(at: $0) }
        #expect(early == .wait && quiet == .wait && !firedBefore)
        #expect(later == [.killDescendants, .wait, .wait, .killSession, .killSession])
        #expect(watchdog.firedAt == 220.5)
    }

    @Test("No timeout, no kill; the session is listed at the first reading and then once per scan interval")
    func scans() {
        var watchdog = Watchdog(timeout: nil, gracePeriod: 30, scanInterval: 1, start: 0)
        let action = watchdog.action(at: 10_000)
        let due = [0.1, 0.9, 1.1, 2.0, 2.1].map { watchdog.scanDue(at: $0) }
        #expect(action == .wait)
        #expect(due == [true, false, true, false, true])
    }

    @Test("E95: the same silence reads as inactivity on the continuous clock and not on the suspending one")
    func readings() {
        // Five seconds of output, then a 600 s sleep, then five more seconds of silence on wake.
        let continuous = [0.0, 5, 605, 610]
        let suspending = [0.0, 5, 5, 10]
        func actions(_ readings: [Double]) -> [Watchdog.Action] {
            var watchdog = Watchdog(timeout: 120, gracePeriod: 30, scanInterval: 1, start: readings[0])
            watchdog.activity(at: readings[1])
            return readings.dropFirst(2).map { watchdog.action(at: $0) }
        }
        #expect(actions(continuous) == [.killDescendants, .wait])
        #expect(actions(suspending) == [.wait, .wait])
    }

    @Test("E95: a silent command is not killed while the supervision clock stalls, as when the machine sleeps")
    func suspensionIsNotInactivity() throws {
        let log = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-e95-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: log) }
        let request = ProcessRequest(
            executable: "/bin/sh", arguments: ["-c", "/bin/sleep 3; echo after"],
            environment: ["PATH": "/usr/bin:/bin"], directory: FileManager.default.temporaryDirectory.path,
            logPath: log.path, inactivityTimeout: 1.5
        )
        // Three seconds of silence on the continuous clock, of which 2.5 s are a stall: 0.5 s awake.
        let stalling = StallingClock()
        stalling.stall(after: 0.3, for: 2.5)
        let started = ContinuousClock.now
        let outcome = try SupervisedProcess.run(request, clock: stalling.clock)
        #expect(RunClock.seconds(started.duration(to: .now)) >= 3, "the command was silent for longer than the timeout")
        #expect(!outcome.timedOut)
        #expect(outcome.termination == .exited(0))
        #expect((try? String(contentsOf: log, encoding: .utf8)) == "after\n")
    }

    @Test("E95: the run clock reads the suspending clock beside the continuous one")
    func awakeClock() throws {
        let awake = try #require(RunClock.monotonic.awake)
        let start = awake()
        Thread.sleep(forTimeInterval: 0.05)
        #expect(awake() - start >= 0.05)
        #expect(SupervisionClock.awake.now() >= 0)
    }
}
