import ArgumentParser
import Foundation
import TDReviewCore

/// `td-review schema` (RP-5, E53): prints the JSON Schema of `td-review pr --format json`.
/// `docs/schema/td-review-pr.schema.json` is this output.
struct SchemaCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "schema",
        abstract: "Print the JSON Schema of `td-review pr --format json` (RP-5)."
    )

    func run() throws {
        print(String(bytes: try PRReportSchema.json(), encoding: .utf8) ?? "", terminator: "")
    }
}
