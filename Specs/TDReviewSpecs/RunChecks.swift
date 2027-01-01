import Gherkin
import TDReviewCore

/// What no run of `td-review pr` can give, so a scenario that says it is wrong.
enum RunChecks {
    private static let notCompiled: Set<Outcome> = [.dncUnit, .dncCollateral, .dncTarget]

    /// R01 and R10 run only the tests whose class reads them there and that could be built (EX-2). Without one,
    /// TD-Review starts no test process.
    static func ranTests(_ arm: Arm, in arms: [ArmResult], rows: [MatrixRow]) throws {
        let hasTests = !arm.isHybrid || rows.contains { row in
            guard MatrixBuilder.meaningful(row.changeClass, in: arm), let outcome = row.outcome(arm) else {
                return false
            }
            if case .harnessIncompatible = outcome {
                return false
            }
            return !notCompiled.contains(outcome)
        }
        try expect(
            hasTests && arms.contains { $0.arm == arm && $0.status == .ran },
            "\(arm.rawValue) ran no test process in this run, so none crashed."
        )
    }

    /// Only running a test again makes a cell FLAKY (EX-5).
    static func flakyCells(_ rows: [MatrixRow], isRunAgain: Bool) throws {
        try expect(
            isRunAgain || !rows.contains { row in row.cells.contains { $0.cell.outcome.group == .indeterminate } },
            "TD-Review runs no test again when the base is broken or the head doesn't build (EX-5), so none is FLAKY."
        )
    }

    /// A test file that doesn't compile on the base breaks the base (EX-4, EX-13), which no step says yet.
    static func baseCompiles(_ rows: [MatrixRow]) throws {
        try expect(
            !rows.contains { row in row.outcome(.r00).map(notCompiled.contains) ?? false },
            "A test that doesn't compile on the base breaks the base (EX-4, EX-13), and no step says that yet."
        )
    }

    /// TD-Review empties a Swift test file that doesn't compile (EX-4), so changing only those can't break the build of
    /// one commit and not the other's.
    static func brokenBuilds(_ count: Int, changedPaths: [ChangedPath]) throws {
        let onlySwiftTests = changedPaths.allSatisfy { file in
            file.pathClass == .providerConfig
                || ([.test, .testSupport].contains(file.pathClass) && file.path.hasSuffix(".swift"))
        }
        try expect(
            count != 1 || !onlySwiftTests,
            "Only Swift test files changed, so nothing can have broken the build of one commit and not the other's."
        )
    }
}
