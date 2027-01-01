import ArgumentParser
import TDReviewCore

/// `td-review rules` (FI-5, NZ-4, E50): prints the rule document, generated from the rule table and
/// FI-5's enumeration. `docs/rules.md` is this output.
struct RulesCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "rules",
        abstract: "Print the rule table: every §7.7 rule, the cells each class reads, and FI-5's enumeration."
    )

    func run() throws {
        let table: RuleTable
        do {
            table = try RuleTable.standard()
        } catch {
            throw ValidationError(error.description)
        }
        print(RuleDocument.markdown(table: table, enumeration: RuleEnumeration.run(table: table)), terminator: "")
    }
}
