import Gherkin
import TDReviewCore

/// The steps of Features/classification: test files at base and at head, and each test's change class.
enum ClassificationSteps {
    /// The columns `Then the change classes are:` can have, each a part of a row of `td-review classify`.
    enum ClassColumn: String, CaseIterable {
        case test
        case changeClass = "class"
        case baseTest = "test at base"
        case direction, reason, marker, cause, flags
        case split = "possible split"

        func value(in row: ClassifiedRow) -> String {
            switch self {
            case .test: row.key.description
            case .changeClass: row.changeClass.rawValue
            case .baseTest: row.baseKey?.description ?? ""
            case .direction: row.direction?.rawValue ?? ""
            case .reason: row.reasons.joined(separator: "; ")
            case .marker: row.silenceMarkers.joined(separator: "; ")
            case .cause: row.supportCauses.map { "\($0.kind.rawValue) \($0.path)" }.joined(separator: "; ")
            case .flags: row.flags.map(\.rawValue).sorted().joined(separator: ", ")
            case .split: Self.possibleSplit(row)
            }
        }

        private static func possibleSplit(_ row: ClassifiedRow) -> String {
            row.links.filter { $0.kind == .possibleSplit }.map(\.target.description).joined(separator: ", ")
        }
    }

    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        for revision in Revision.allCases {
            try registry.define("the test file at \(revision.rawValue):") { world, context in
                try world.tests.write(try context.docString().content, to: ClassificationWorld.testFile, at: revision)
            }
            try registry.define("the file {string} at \(revision.rawValue):") { world, context in
                try world.tests.write(try context.docString().content, to: context.arguments[0].text, at: revision)
            }
        }
        try registry.define("the test file, the same at base and head:") { world, context in
            for revision in Revision.allCases {
                try world.tests.write(try context.docString().content, to: ClassificationWorld.testFile, at: revision)
            }
        }
        try registry.define("the tests are classified") { world, _ in
            try world.tests.classify()
        }
        try registry.define("the change classes are:") { world, context in
            let table = try StepTable<ClassColumn>(context.dataTable(), first: .test)
            let rows = try world.review.isJudged ? world.review.classes : world.tests.requireRows()
            try table.check(rows, what: "The change classes") { column, row in
                column.value(in: row)
            }
        }
    }
}
