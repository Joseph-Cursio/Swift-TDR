@testable import TDReviewCore

/// E94: a fixed timing block: a Tier 2 run with every phase used somewhere, and R10 skipped.
enum TimingFixture {
    static let swiftTesting = "swift-testing"
    static let xctest = "xctest"

    static var r11: ArmTiming {
        var arm = ArmTiming(arm: .r11)
        arm.export = PhaseTime(seconds: 0.5, times: 1)
        arm.resolution = PhaseTime(seconds: 1.5, times: 1)
        arm.build = PhaseTime(seconds: 60, times: 3)
        arm.tests = [xctest: PhaseTime(seconds: 3, times: 1), swiftTesting: PhaseTime(seconds: 9, times: 1)]
        arm.selectionTests = [swiftTesting: PhaseTime(seconds: 2, times: 1)]
        arm.rebuild = PhaseTime(seconds: 8, times: 2)
        arm.reruns = PhaseTime(seconds: 1, times: 1)
        arm.repeats = PhaseTime(seconds: 2, times: 2)
        return arm
    }

    static var arms: [ArmTiming] {
        var r00 = ArmTiming(arm: .r00)
        r00.export = PhaseTime(seconds: 0.4, times: 1)
        r00.build = PhaseTime(seconds: 80.1234, times: 3)
        r00.tests = [swiftTesting: PhaseTime(seconds: 10.2, times: 1), xctest: PhaseTime(seconds: 4.1, times: 1)]
        var r01 = ArmTiming(arm: .r01)
        r01.swap = PhaseTime(seconds: 0.3, times: 1)
        r01.build = PhaseTime(seconds: 20, times: 4)
        r01.repairRounds = 1
        r01.tests = [swiftTesting: PhaseTime(seconds: 2, times: 1)]
        // Out of order on purpose: RunTiming sorts by arm.
        return [r11, r00, r01, ArmTiming(arm: .r10)]
    }

    /// Total 250 s; head build+test 1.5 + 60 + 9 + 3 = 73.5 s; multiplier 3.401….
    static var timing: RunTiming {
        RunTiming(
            totalSeconds: 250, classificationSeconds: 1.2, findingsSeconds: 0.3, arms: arms,
            headBuildTestSeconds: r11.buildAndTestSeconds
        )
    }

    /// `report` with ``timing``.
    static func timed(_ report: MatrixReport, _ timing: RunTiming = timing) -> MatrixReport {
        var timed = report
        timed.timing = timing
        return timed
    }
}
