import Gherkin
import RevidCore

/// The steps of Features/config: a `.revid.yml`, the command line, and what they resolve to.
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
        try defineThen(in: &registry)
    }

    private static func defineGiven(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the .revid.yml:") { world, context in
            try world.config.setFile(try context.docString().content)
        }
        try registry.define("no .revid.yml") { world, _ in
            try world.config.setFile(nil)
        }
        try registry.define("the command line has {word} {word}") { world, context in
            try world.config.addOption(context.arguments[0].text, context.arguments[1].text)
        }
        try registry.define("the configuration is read") { world, _ in
            try world.config.read()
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
        try registry.define("revid refuses it at line {int}: {string}") { world, context in
            let error = try world.config.requireError()
            let place = error.line.map(String.init) ?? "no line"
            try expectEqual(
                rows: [[place, error.message]], [context.arguments.map(\.text)],
                what: "The error", header: ["line", "message"]
            )
        }
        try registry.define("revid refuses it, naming no line: {string}") { world, context in
            let error = try world.config.requireError()
            let place = error.line.map(String.init) ?? "no line"
            try expectEqual(
                rows: [[place, error.message]], [["no line", context.arguments[0].text]],
                what: "The error", header: ["line", "message"]
            )
        }
    }

    /// A value as `revid config --explain` prints it: a list joined with commas, `none` when it is empty.
    static func value(of entry: ConfigEntry) -> String {
        entry.values.isEmpty ? "none" : entry.values.joined(separator: ", ")
    }
}
