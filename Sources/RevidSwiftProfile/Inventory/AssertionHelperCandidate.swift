/// E106: a helper that qualifies structurally at one revision (``AssertionHelperQualifier``),
/// with what folding it into its callers needs.
struct AssertionHelperCandidate {
    var id: AssertionHelperID
    var declaration: HelperDeclaration
    /// An assertion ``AssertionRecognizer`` recognises by form (not `opaque`): folding needs one
    /// at either revision.
    var hasRecognisedAssertion: Bool
    /// SW-15, D4: the silence markers in the helper's body, which join each caller's.
    var silenceMarkers: [SilenceMarker]
    /// D15: under `#if` or `@available` (its own, its type's or its extension's), or `#if` in
    /// its body.
    var isConfigDependent: Bool
}
