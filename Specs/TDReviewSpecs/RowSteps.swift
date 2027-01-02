import Gherkin
import TDReviewCore

/// The steps of Features/rules: one test's row of cells, judged by the rule table (§7.7).
enum RowSteps {
    /// The columns `Then the recorded findings are:` can have.
    enum FindingColumn: String, CaseIterable {
        case rule, level, note

        func value(in finding: Finding) -> String {
            switch self {
            case .rule: finding.rule.rawValue
            case .level: finding.level.rawValue
            case .note: finding.annotations.joined(separator: "; ")
            }
        }
    }

    /// The columns `Then the test is reported as:` can have.
    enum TestColumn: String, CaseIterable {
        case changeClass = "class"
        case direction, flags
        case changedCode = "changed code"

        func value(in row: MatrixRow) -> String {
            switch self {
            case .changeClass: row.changeClass.rawValue
            case .direction: row.facts.direction?.rawValue ?? ""
            case .flags: row.facts.flags.map(\.rawValue).joined(separator: ", ")
            case .changedCode: (row.verdict?.links ?? []).map(\.hunk.description).joined(separator: ", ")
            }
        }
    }

    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        try defineTest(in: &registry)
        try defineCells(in: &registry)
        try defineRun(in: &registry)
        try defineWhen(in: &registry)
        try defineThen(in: &registry)
    }

    private static func defineTest(in registry: inout StepRegistry<SpecWorld>) throws {
        for article in ["a", "an"] {
            try registry.define("\(article) {word} test") { world, context in
                world.row.changeClass = try RowWorld.changeClass(context.arguments[0].text)
            }
        }
        try registry.define("the edit to its assertions is {word}") { world, context in
            let text = context.arguments[0].text
            guard let direction = AssertionDirection(rawValue: text), direction != .equivalent else {
                throw StepFailure("\"\(text)\" is no direction: stricter, looser, changed or unknown.")
            }
            world.row.direction = direction
        }
        try registry.define("it is an XCTest test") { world, _ in
            world.row.framework = "xctest"
        }
        try registry.define("its inputs are random") { world, _ in
            world.row.hasRandomInputs = true
        }
        try registry.define("it is the only test that names the changed code") { world, _ in
            world.row.link = .onlyThisTest
        }
        try registry.define("another new test that names the same changed code fails without the change") { world, _ in
            world.row.link = .anotherDemonstrates
        }
        try registry.define("another new test that names the same changed code passes without the change") { world, _ in
            world.row.link = .anotherPassesAnyway
        }
        try registry.define("two new tests with the same body name the same changed code") { world, _ in
            world.row.link = .twoCopies
        }
        try registry.define("its whole test target was removed") { world, _ in
            world.row.isTargetRemoved = true
        }
        try registry.define("its compile errors name that code") { world, _ in
            world.row.hasErrorsNamingHunk = true
        }
    }

    /// One to four cells, each an arm and its outcome: `its cells are R00 PASS and R11 FAIL@A`.
    private static func defineCells(in registry: inout StepRegistry<SpecWorld>) throws {
        let phrases = [
            "its only cell is {word} {word}",
            "its cells are {word} {word} and {word} {word}",
            "its cells are {word} {word}, {word} {word} and {word} {word}",
            "its cells are {word} {word}, {word} {word}, {word} {word} and {word} {word}",
        ]
        for phrase in phrases {
            try registry.define(phrase) { world, context in
                let words = context.arguments.map(\.text)
                for index in stride(from: 0, to: words.count, by: 2) {
                    try world.row.setCell(words[index], words[index + 1])
                }
            }
        }
        try registry.define("its {word} is {word} when every test runs") { world, context in
            try world.row.setFullRun(context.arguments[0].text, context.arguments[1].text)
        }
    }

    private static func defineRun(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the run is at tier {int}") { world, context in
            guard case let .int(number) = context.arguments[0], let tier = Tier(rawValue: number) else {
                throw StepFailure("The tiers are 0, 1 and 2.")
            }
            world.row.tier = tier
            try world.run.setTier(tier)
        }
        try registry.define("the pull request changes only tests") { world, _ in
            world.row.isTestOnly = true
        }
        try registry.define("the base revision does not build") { world, _ in
            world.row.buildFailed.insert(.base)
            world.run.buildFailed.insert(.base)
        }
        try registry.define("the head revision does not build") { world, _ in
            world.row.buildFailed.insert(.head)
            world.run.buildFailed.insert(.head)
        }
    }

    private static func defineWhen(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the row is judged") { world, _ in
            try world.row.judge()
        }
        try registry.define("a row matches both {word} and {word}") { world, context in
            try world.row.pickPrimary(among: context.arguments.map(\.text))
        }
    }

    private static func defineThen(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the primary finding is {word} at level {word}") { world, context in
            let primary = try world.row.requireVerdict().primaryFinding
            try expectEqual(
                rows: [[primary.rule.rawValue, primary.level.rawValue]], [context.arguments.map(\.text)],
                what: "The primary finding", header: ["rule", "level"]
            )
        }
        try registry.define("it reads {string}") { world, context in
            let primary = try world.row.requireVerdict().primaryFinding
            try expectEqual(primary.longLabel, context.arguments[0].text, what: "The primary finding's text")
        }
        try registry.define("the test is reported as:") { world, context in
            let table = try StepTable<TestColumn>(context.dataTable(), first: .changeClass)
            try table.check([try world.row.requireRow()], what: "The reported test") { column, row in
                column.value(in: row)
            }
        }
        try registry.define("the recorded findings are:") { world, context in
            let table = try StepTable<FindingColumn>(context.dataTable(), first: .rule)
            try table.check(try world.row.requireVerdict().findings, what: "The recorded findings") { column, finding in
                column.value(in: finding)
            }
        }
    }
}
