import Gherkin
import RevidCore

/// The steps of Features/rules/whole_run: every test of a run, judged by the rules about the run (E47).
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

    static let judged = "the run is judged"
    static let findings = "the run's findings are:"

    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        try defineGiven(in: &registry)
        try registry.define(judged) { world, _ in
            try world.run.judge()
        }
        try defineThen(in: &registry)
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
        try registry.define(findings) { world, context in
            let table = try StepTable<FindingColumn>(context.dataTable(), first: .rule)
            try expect(!table.rows.isEmpty, "The table has no row. Write \"the run has no findings\".")
            try table.check(try world.run.requireReport().runFindings, what: "The run's findings") { column, finding in
                column.value(in: finding)
            }
        }
        try registry.define("the run has no findings") { world, _ in
            let lines = try world.run.requireReport().runFindings.map(\.line)
            try expect(lines.isEmpty, "The run has findings: \(lines.joined(separator: " · "))")
        }
        try registry.define("the provenance says {string}") { world, context in
            let lines = FindingsProvenance.lines(try world.run.requireReport(), linkage: nil)
            try expect(
                lines.contains(context.arguments[0].text),
                "The provenance has no such line. Its lines are:\n  " + lines.joined(separator: "\n  ")
            )
        }
    }
}
