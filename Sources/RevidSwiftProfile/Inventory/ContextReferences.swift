/// SW-14: what one declaration (a test, or a support declaration) refers to: the names it
/// uses (``ContextReferenceVisitor``) and the resources it names by literal.
struct ContextReferences: Hashable {
    var names: Set<String> = []
    /// D9 (#42): those of ``names`` that Swift looks up from where they are written (``LexicalReach``): used alone or
    /// after `self`, `Self` or `super`, and no local's. A member of anything else isn't one.
    var bareNames: Set<String> = []
    /// D9 (#42): those of ``names`` used as a member of anything else (`ledger.total`, `.total`, `Ledger.total`).
    var memberNames: Set<String> = []
    /// D9 (#48): the names in a type's inheritance clause, which are in ``names`` and ``bareNames`` too.
    var inheritedNames: Set<String> = []
    /// `name` or `name.ext`, from `forResource:` (and `withExtension:` / `ofType:`) string literals.
    /// ``anyResource`` when the declaration reads a resource whose name is not a literal.
    var resources: Set<String> = []

    /// CL-2, SW-14 (E79): the entry of a read with a computed name, which
    /// ``TestContextBuilder`` spells as ``ContextMember/anyResource``.
    static let anyResource = "*"

    mutating func formUnion(_ other: Self) {
        names.formUnion(other.names)
        bareNames.formUnion(other.bareNames)
        memberNames.formUnion(other.memberNames)
        inheritedNames.formUnion(other.inheritedNames)
        resources.formUnion(other.resources)
    }
}
