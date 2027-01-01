import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-26, OQ-11: the same probe package on Linux (`Probes/StreamProbe/run-linux.sh`, the official
/// Swift 6.4.4 image). The event stream reads as on macOS, and so
/// does XCTest's console in its own dialect (E112).
@Suite("M0 probe captures from Linux")
struct LinuxStreamProbeTests {
    private static func labels(_ reading: RunReading) -> [String: String] {
        Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.key.name, $0.outcome?.label ?? "unresolved") })
    }

    @Test("Every Swift Testing probe maps to the outcome it has on macOS", arguments: ["6.4", "6.3"])
    func swiftTestingOutcomes(version: String) throws {
        let reading = try StreamProbeCaptures.readStream(
            "stream-\(version)", version: version, in: StreamProbeCaptures.linux
        )
        #expect(Self.labels(reading) == StreamProbeOutcomeTests.swiftTestingExpected)
        #expect(reading.warnings.isEmpty)
        #expect(reading.unresolved.isEmpty)
        // Evidence too: locations, messages and sites are macOS's (the order of tests is the reader's).
        let macOS = try StreamProbeCaptures.readStream("stream-\(version)", version: version)
        #expect(reading.tests == macOS.tests)
    }

    @Test("SW-19: a trap ends the stream early, as on macOS")
    func crashedProcess() throws {
        let reading = try StreamProbeCaptures.readStream("crash-6.4", in: StreamProbeCaptures.linux)
        // The test running beside the trap may or may not have ended first: a race, so not checked.
        #expect(Self.labels(reading)["traps()"] == "unresolved")
        #expect(reading.processes.last?.completed == false)
    }

    @Test("NO-2, E112: a Swift Testing crash's log keeps the fatal error and the production frame")
    func crashLog() throws {
        let console = try StreamProbeCaptures.text("crash-6.4.console.txt", in: StreamProbeCaptures.linux)
        let run = SwiftTestRun(
            outcome: ProcessOutcome(termination: .exited(1), timedOut: false, logPath: ""),
            reading: nil, console: console, warnings: []
        )
        #expect(run.logTail.contains("Fatal error: probe trap"))
        #expect(run.logTail.contains("Sources/ProbeLib/ProbeLib.swift:11:42"))
        #expect(run.logTail.contains("exited with unexpected signal code 5"))
    }

    @Test("SW-3, E112: every XCTest probe maps to the outcome it has on macOS")
    func xctestOutcomes() throws {
        for (capture, count) in [("xctest-parallel", 6), ("xctest-crash", 3)] {
            let linux = try StreamProbeCaptures.readXCTest(capture, in: StreamProbeCaptures.linux)
            let macOS = Self.labels(try StreamProbeCaptures.readXCTest(capture))
            // The rest use Apple-only API, or are nested or private classes (`run.sh`).
            #expect(linux.tests.count == count)
            #expect(Self.labels(linux) == macOS.filter { name, _ in linux.tests.contains { $0.key.name == name } })
            #expect(linux.warnings.isEmpty)
        }
    }
}
