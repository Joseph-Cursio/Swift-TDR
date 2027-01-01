import Gherkin
import TDReviewCore

/// The steps of Features/config: the copies of `.td-review.yml`, the command line, and what they resolve to.
enum ConfigSteps {
    /// The columns `Then the settings are:` can have.
    enum SettingColumn: String, CaseIterable {
        case setting, value, source

        func value(in entry: ConfigEntry) -> String {
            switch self {
            case .setting: entry.key
            case .value: ConfigSteps.value(of: entry)
            case .source: entry.source
            }
        }
    }

    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        try defineGiven(in: &registry)
        try defineCopies(in: &registry)
        try defineThen(in: &registry)
        try defineSource(in: &registry)
    }

    private static func defineGiven(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the .td-review.yml:") { world, context in
            try world.config.setFile(try context.docString().content)
        }
        try registry.define("no .td-review.yml") { world, _ in
            try world.config.setFile(nil)
        }
        try registry.define("the command line has {word} {word}") { world, context in
            try world.config.addOption(context.arguments[0].text, context.arguments[1].text)
        }
        try registry.define("the configuration is read") { world, _ in
            try world.config.read()
        }
    }

    /// The files that are not the base commit's `.td-review.yml` (E57).
    private static func defineCopies(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the .td-review.yml at head:") { world, context in
            try world.config.setHeadFile(try context.docString().content)
        }
        try registry.define("no .td-review.yml at head") { world, _ in
            try world.config.setHeadFile(nil)
        }
        try registry.define("main has since changed the .td-review.yml to:") { world, context in
            try world.config.setMainFile(try context.docString().content)
        }
        try registry.define("a .revid.yml, as the file was called before:") { world, context in
            try world.config.setFormerFile(try context.docString().content)
        }
        try registry.define("an uncommitted {word}:") { world, context in
            try world.config.addUncommitted(context.arguments[0].text, try context.docString().content)
        }
        try registry.define(
            "the package is in {word}, and the repository root has its own .td-review.yml:"
        ) { world, context in
            try world.config.setPackage(context.arguments[0].text, rootFile: try context.docString().content)
        }
    }

    private static func defineThen(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the settings are:") { world, context in
            let table = try StepTable<SettingColumn>(context.dataTable(), first: .setting)
            try table.check(try world.config.requireSettings(), what: "The settings") { column, entry in
                column.value(in: entry)
            }
        }
        try registry.define("the setting {word} is {string}, from {string}") { world, context in
            let words = context.arguments.map(\.text)
            let entry = try world.config.requireSettings().first { $0.key == words[0] }
            try expectEqual(
                rows: entry.map { [[$0.key, value(of: $0), $0.source]] } ?? [], [words],
                what: "The setting", header: SettingColumn.allCases.map(\.rawValue)
            )
        }
        try registry.define("TD-Review refuses it at line {int}: {string}") { world, context in
            let error = try world.config.requireError()
            let place = error.line.map(String.init) ?? "no line"
            try expectEqual(
                rows: [[place, error.message]], [context.arguments.map(\.text)],
                what: "The error", header: ["line", "message"]
            )
        }
    }

    /// Which file was read, and what TD-Review says about the others (E57).
    private static func defineSource(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the configuration comes from {string}") { world, context in
            let source = try world.config.requireSource()
            try expectEqual(source, context.arguments[0].text, what: "Where the configuration comes from")
        }
        try registry.define("TD-Review warns {string}") { world, context in
            let warnings = try world.config.requireWarnings()
            try expectEqual(warnings, [context.arguments[0].text], what: "The warnings")
        }
        try registry.define("TD-Review gives the warnings:") { world, context in
            let expected = try context.docString().content.split(separator: "\n").map(String.init)
            try expectEqual(try world.config.requireWarnings(), expected, what: "The warnings")
        }
        try registry.define("TD-Review gives no warning") { world, _ in
            try expectEqual(try world.config.requireWarnings(), [], what: "The warnings")
        }
        try registry.define("TD-Review stops with {string}") { world, context in
            let error = try world.config.requireError().description
            try expectEqual(error, context.arguments[0].text, what: "The error")
        }
    }

    /// A value as `td-review config --explain` prints it: a list joined with commas, `none` when it is empty.
    static func value(of entry: ConfigEntry) -> String {
        entry.values.isEmpty ? "none" : entry.values.joined(separator: ", ")
    }
}
