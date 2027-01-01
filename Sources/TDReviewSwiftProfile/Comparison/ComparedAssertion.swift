import TDReviewCore

/// D12: one assertion as the comparator reads it: rewritten under the binding pairing, with what
/// its re-pointed locals stand for.
struct ComparedAssertion {
    var fact: AssertionFact
    /// ``LocalBindingPairing/repointedReferents(in:side:depth:)`` of a comparison with an expected
    /// literal, each once; empty for every other relation, whose subject joins the signature.
    var repointed: [String]
    /// ``AssertionFact/subjectDefinition`` as extracted: its placeholders are not rewritten.
    var definition: String
}
