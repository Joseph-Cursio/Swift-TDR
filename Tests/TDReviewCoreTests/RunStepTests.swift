import Synchronization
import TDReviewCore
import Testing

@Suite("E156: the line that says which step a run is at")
struct RunStepTests {
    @Test("Each of the four runs has its own words", arguments: [
        (Arm.r00, "old code"), (.r01, "new tests on the old code"), (.r10, "old tests on the new code"),
        (.r11, "new code"),
    ])
    func names(arm: Arm, name: String) {
        #expect(RunStep.building(arm).text == "\(name): building")
        #expect(RunStep.rebuilding(arm).text == "\(name): building again")
        #expect(RunStep.testing(arm).text == "\(name): running tests")
        #expect(RunStep.comparingWith(arm).text == "\(name): running some tests again, to compare")
        #expect(RunStep.rerunning(arm).text.hasPrefix("\(name): running tests again that gave no result"))
    }

    @Test("It counts the tests it repeats")
    func repeats() {
        #expect(RunStep.repeating(.r11, tests: 1).text == "new code: repeating 1 test, to confirm a changed result")
        #expect(RunStep.repeating(.r11, tests: 2).text == "new code: repeating 2 tests, to confirm a changed result")
    }

    @Test("Whole seconds since the run began come first, one below the other", arguments: [
        (0, "   0 s  writing the report"), (41.9, "  41 s  writing the report"),
        (1_234, "1234 s  writing the report"), (12_345, "12345 s  writing the report"),
    ])
    func line(seconds: Double, line: String) {
        let now = Mutex(100.0)
        let progress = RunProgress(clock: RunClock { now.withLock(\.self) })
        now.withLock { $0 += seconds }
        #expect(progress.line(.reporting) == line)
    }
}
