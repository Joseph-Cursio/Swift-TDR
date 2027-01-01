@testable import TDReviewCore
import Testing

/// A rule table that breaks one FI-4 invariant, and a fragment of the message that names it.
struct BrokenRuleTable: Sendable, CustomTestStringConvertible {
    var name: String
    var specs: [RuleSpec]
    var message: String

    init(_ name: String, _ specs: [RuleSpec], _ message: String) {
        self.name = name
        self.specs = specs
        self.message = message
    }

    var testDescription: String { name }
}
