import TDReviewCore

/// D12: what makes two assertions equivalent: strength, relation, expected literals,
/// tolerance, condition depth, and whether the assertion is swallowed or in a known issue. For a comparison
/// with an expected literal the subject operand is left out, so renaming a local is structural
/// (CL-3); ``SubjectComparison`` asks whether it is computed from something else.
/// For a relation with no expected literal (`truth`, `nil`, `throws`, a comparison of
/// two non-literals, …) the subject is the oracle and joins the signature, with its local
/// placeholders already rewritten by D12's binding pairing (``LocalBindingPairing``): a paired
/// local reads the same on both sides, an unpaired one as its definition. Expected values are
/// canonical (trailing commas, numeric values, string content) and orientation is canonical
/// (`5 < x` reads `x > 5`), both done at extraction. An opaque assertion's whole canonical
/// text is its identity, so any other change to it reads `unknown`.
struct AssertionSignature: Hashable {
    var strength: AssertionFact.Strength
    var relation: String
    var expected: [String]
    var tolerance: String?
    /// D12: how many conditions enclose the assertion.
    var conditionDepth: Int
    var isSwallowed: Bool
    var isInKnownIssue: Bool
    /// The canonical subject, for relations with no expected literal; the full call text
    /// for opaque assertions.
    var subject: String?
    /// D12: for a comparison with an expected literal, what its re-pointed locals stand for.
    var repointed: [String]

    init(_ compared: ComparedAssertion) {
        let fact = compared.fact
        repointed = compared.repointed
        strength = fact.strength
        relation = fact.relation
        expected = fact.expected
        tolerance = fact.tolerance
        conditionDepth = fact.conditionDepth
        isSwallowed = fact.isSwallowed
        isInKnownIssue = fact.isInKnownIssue
        subject = Self.subjectIsOracle(fact) ? fact.subject : nil
    }

    /// D12: whether two comparisons with an expected literal are one although a re-pointed local is in the subject of
    /// only one: a call written out, and a local that took over a name for it. Then the rewritten subjects are equal.
    /// One inlined too deep to be read (`⟨?name⟩`) proves nothing.
    static func readAlike(_ base: ComparedAssertion, _ head: ComparedAssertion) -> Bool {
        guard base.repointed != head.repointed, base.fact.subject == head.fact.subject,
              !base.fact.subject.contains("⟨?") else {
            return false
        }
        var (old, new) = (Self(base), Self(head))
        (old.repointed, new.repointed) = ([], [])
        return old == new
    }

    /// D12: the subject joins the signature when there is no expected literal, and is the
    /// identity of an opaque assertion.
    static func subjectIsOracle(_ fact: AssertionFact) -> Bool {
        fact.relation == AssertionPairComparison.opaqueRelation || fact.expected.isEmpty
    }
}
