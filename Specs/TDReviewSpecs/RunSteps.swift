import Gherkin
import TDReviewCore

/// The steps of Features/rules/whole_run, known_flaky, headline and repeats: every test of a run, judged together
/// (E47, CF-2, RP-2, EX-5).
enum RunSteps {
    /// The columns `Then the run's findings are:` can have.
    enum FindingColumn: String, CaseIterable {
        case rule, level, title, evidence, tests

        func value(in finding: RunFinding) -> String {
            switch self {
            case .rule: finding.rule.rawValue
            case .level: finding.level.rawValue
            case .title: finding.title
            case .evidence: finding.evidence ?? ""
            case .tests: finding.members.map(\.description).joined(separator: ", ")
            }
        }
    }

    /// The columns `Then the tests' findings are:` can have.
    enum TestColumn: String, CaseIterable {
        case test, finding, level, note, recorded

        func value(of test: TestKey, _ verdict: RowVerdict) -> String {
            switch self {
            case .test: test.description
            case .finding: verdict.primaryFinding.longLabel
            case .level: verdict.level.rawValue
            case .note: verdict.annotations.joined(separator: "; ")
            case .recorded: verdict.findings.map(\.rule.rawValue).joined(separator: ", ")
            }
        }
    }

    /// The columns `Then the tests run again are:` has.
    enum RepeatColumn: String, CaseIterable {
        case test, cells

        func value(of request: RepeatRequest) -> String {
            switch self {
            case .test: request.row.key.description
            case .cells: request.arms.map(\.rawValue).joined(separator: ", ")
            }
        }
    }

    static let judged = "the run is judged"
    static let findings = "the run's findings are:"

    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        try defineGiven(in: &registry)
        try registry.define(judged) { world, _ in
            try world.run.judge(knownFlaky: try world.config.readKnownFlaky())
        }
        try defineThen(in: &registry)
        try defineRepeats(in: &registry)
        try defineReportLines(in: &registry)
    }

    private static func defineRepeats(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the runs after the first give:") { world, context in
            try world.run.setLaterRuns(try context.dataTable())
        }
        try registry.define("the tests run again are:") { world, context in
            let table = try StepTable<RepeatColumn>(context.dataTable(), first: .test)
            try expect(!table.rows.isEmpty, "The table has no row. Write \"no test is run again\".")
            try table.check(try world.run.requireRepeats(), what: "The tests run again") { column, request in
                column.value(of: request)
            }
        }
        try registry.define("no test is run again") { world, _ in
            let tests = try world.run.requireRepeats().map(\.row.key.description)
            try expect(tests.isEmpty, "Run again: \(tests.joined(separator: ", "))")
        }
    }

    private static func defineGiven(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the pull request changes {word}") { world, context in
            try world.run.change(context.arguments[0].text)
        }
        try registry.define("the tests are:") { world, context in
            try world.run.setTests(try context.dataTable())
        }
        try registry.define("the modules each test target uses are:") { world, context in
            try world.run.setModules(try context.dataTable())
        }
        try registry.define("the targets can't be read from Package.swift") { world, _ in
            world.run.setTargetsUnreadable()
        }
        try registry.define(
            "a test process of {word} crashed while {word} and {word} ran, and neither crashes alone"
        ) { world, context in
            let words = context.arguments.map(\.text)
            try world.run.crash(in: words[0], running: Array(words.dropFirst()))
        }
        try registry.define("a test process of {word} crashed with no test running") { world, context in
            try world.run.crash(in: context.arguments[0].text, running: [])
        }
    }

    private static func defineThen(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the tests' findings are:") { world, context in
            let table = try StepTable<TestColumn>(context.dataTable(), first: .test)
            try table.check(try world.judged.requireVerdicts(), what: "The tests' findings") { column, item in
                column.value(of: item.test, item.verdict)
            }
        }
        try registry.define(findings) { world, context in
            let table = try StepTable<FindingColumn>(context.dataTable(), first: .rule)
            try expect(!table.rows.isEmpty, "The table has no row. Write \"the run has no findings\".")
            let runFindings = try world.judged.requireReport().runFindings
            try table.check(runFindings, what: "The run's findings") { column, finding in
                column.value(in: finding)
            }
        }
        try registry.define("the run has no findings") { world, _ in
            let lines = try world.judged.requireReport().runFindings.map(\.line)
            try expect(lines.isEmpty, "The run has findings: \(lines.joined(separator: " · "))")
        }
    }

    private static func defineReportLines(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the headline says {string}") { world, context in
            try expectLine(context.arguments[0].text, in: try world.judged.requireHeadline(), of: "headline")
        }
        try registry.define("the provenance says {string}") { world, context in
            let lines = FindingsProvenance.lines(try world.judged.requireReport(), linkage: world.judged.linkage)
            try expectLine(context.arguments[0].text, in: lines, of: "provenance")
        }
    }

    private static func expectLine(_ line: String, in lines: [String], of part: String) throws {
        try expect(
            lines.contains(line),
            "The \(part) has no such line. Its lines are:\n  " + lines.joined(separator: "\n  ")
        )
    }
}
