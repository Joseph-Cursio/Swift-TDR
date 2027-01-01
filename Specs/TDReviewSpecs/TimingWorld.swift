import Gherkin
import TDReviewCore

/// How long the parts of a run took, and what the report ends with (E94).
struct TimingWorld {
    /// The columns `Given the arms took, in seconds:` can have.
    enum Column: String, CaseIterable {
        case arm, build, tests, repeats
    }

    private var arms: [ArmTiming] = []
    private var total: Int?
    private var asleep: Int?
    private var lines: [String]?

    /// `Given the arms took, in seconds:`: one build, one run of the tests and, for the tests that run again, one
    /// process in each arm. An empty cell is a part that didn't run.
    mutating func setArms(_ dataTable: DataTable) throws {
        try expect(arms.isEmpty, "The scenario says twice what the arms took.")
        let table = try StepTable<Column>(dataTable, first: .arm)
        arms = try table.rows.map { row in
            var timing = ArmTiming(arm: try RunWorld.arm(row[0]))
            for (column, given) in zip(table.columns, row).dropFirst() where !given.isEmpty {
                guard let seconds = Double(given), seconds > 0 else {
                    throw StepFailure("\"\(given)\" is no time. Leave out what an arm didn't do.")
                }
                let time = PhaseTime(seconds: seconds, times: 1)
                switch column {
                case .arm: break
                case .build: timing.build = time
                case .tests: timing.tests["swift-testing"] = time
                case .repeats: timing.repeats = time
                }
            }
            return timing
        }
    }

    mutating func setTotal(_ seconds: Int, asleep: Int? = nil) throws {
        try expect(total == nil, "The scenario says twice how long the run took.")
        total = seconds
        self.asleep = asleep
    }

    /// `When the time is written down`. The head's tests ran if R11 has a time for them.
    mutating func write() throws {
        guard let total else { throw StepFailure("Say how long the whole run took.") }
        let head = arms.first { $0.arm == .r11 }.flatMap { $0.tests.isEmpty ? nil : $0.buildAndTestSeconds }
        lines = TimingRenderer.lines(RunTiming(
            totalSeconds: Double(total), classificationSeconds: 0, findingsSeconds: 0, arms: arms,
            headBuildTestSeconds: head, suspendedSeconds: asleep.map(Double.init)
        ))
    }

    /// The block, without the two spaces before each of its lines; nil before the When step.
    var text: String? {
        lines.map { lines in lines.map { $0.hasPrefix("  ") ? String($0.dropFirst(2)) : $0 }.joined(separator: "\n") }
    }
}
