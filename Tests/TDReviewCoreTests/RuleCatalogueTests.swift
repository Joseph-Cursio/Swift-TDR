@testable import TDReviewCore
import Testing

/// RP-1: the rule-table fingerprint hashes everything the evaluator reads.
@Suite("Rule catalogue: what RP-1's fingerprint hashes")
struct RuleCatalogueTests {
    static func catalogue(replacing id: RuleID, _ change: (inout RuleSpec) -> Void) -> String {
        let specs = RuleTable.standardSpecs.map { spec in
            var copy = spec
            if spec.id == id { change(&copy) }
            return copy
        }
        return RuleCatalogue.text(RuleTable(unchecked: specs))
    }

    /// Changes the evaluator reads that leave the rule's §7.7 prose (`prdCells`) alone.
    static let changes: [(name: String, text: String)] = [
        ("X1r's fact", catalogue(replacing: .x1r) { $0.facts = [.replacement(false)] }),
        ("an alternative's predicate", catalogue(replacing: .x05) {
            $0.pattern.alternatives[1].cells[0].predicate = .xfail
        }),
        ("an alternative's requirement", catalogue(replacing: .n05) {
            $0.pattern.alternatives[0].requires = [.linkage]
        }),
        ("whether P takes a known issue", catalogue(replacing: .u02) { $0.knownIssueAsPass = false }),
        ("the rule it yields to", catalogue(replacing: .s03) { $0.yieldsTo = nil }),
        ("U10's fact", catalogue(replacing: .u10) { $0.facts = [] }),
        ("a relation", catalogue(replacing: .u05) { $0.pattern.alternatives[0].relations = [] }),
        ("the group slot", catalogue(replacing: .x01) { $0.groupSlot = .old }),
        ("why flagged", catalogue(replacing: .u02) { $0.text.whyFlagged += "." }),
        ("why benign", catalogue(replacing: .u02) { $0.text.whyBenign += "." }),
        ("the escalation's condition", catalogue(replacing: .x02) {
            $0 = $0.escalating(.linksUnclaimedHunk, to: .suspicious)
        }),
    ]

    @Test("The same table gives the same catalogue")
    func deterministic() throws {
        let standard = try RuleTable.standard()
        #expect(RuleCatalogue.text(standard) == RuleCatalogue.text(RuleTable(unchecked: RuleTable.standardSpecs)))
    }

    @Test("Each change the evaluator reads changes the catalogue", arguments: changes.indices)
    func changed(_ index: Int) throws {
        let (name, text) = Self.changes[index]
        #expect(text != RuleCatalogue.text(try RuleTable.standard()), "\(name)")
    }
}
