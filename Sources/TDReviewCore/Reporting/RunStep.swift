/// A step of `td-review pr` that can take a while, for whoever waits for the report (E156).
///
/// It goes to standard error when the step begins and never into the report, which is the same for the same commits
/// (NFR-1).
public enum RunStep: Hashable, Sendable {
    /// Reading both commits, and matching their tests.
    case comparing
    /// Writing the arm's code and tests to its workspace, and building them, repair included (EX-4).
    case building(Arm)
    /// Going back to an arm whose tests were on disk before: they are built again.
    case rebuilding(Arm)
    case testing(Arm)
    /// EX-9: the tests that a crash or a hang left without a result.
    case rerunning(Arm)
    /// EX-6: the tests that a hybrid ran, in its pure partner.
    case comparingWith(Arm)
    /// EX-5: this many tests, each alone.
    case repeating(Arm, tests: Int)
    case reporting

    /// What the run does now, in the README's words for the four runs.
    public var text: String {
        switch self {
        case .comparing:
            "comparing the tests of the two commits"

        case .building(let arm):
            "\(Self.name(arm)): building"

        case .rebuilding(let arm):
            "\(Self.name(arm)): building again"

        case .testing(let arm):
            "\(Self.name(arm)): running tests"

        case .rerunning(let arm):
            "\(Self.name(arm)): running tests again that gave no result, as after a crash or a hang"

        case .comparingWith(let arm):
            "\(Self.name(arm)): running some tests again, to compare"

        case let .repeating(arm, tests):
            "\(Self.name(arm)): repeating \(tests) test\(tests == 1 ? "" : "s"), to confirm a changed result"

        case .reporting:
            "writing the report"
        }
    }

    private static func name(_ arm: Arm) -> String {
        switch arm {
        case .r00: "old code"
        case .r01: "new tests on the old code"
        case .r10: "old tests on the new code"
        case .r11: "new code"
        }
    }
}
