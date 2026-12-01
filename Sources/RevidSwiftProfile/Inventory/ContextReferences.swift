/// SW-14: what one declaration (a test, or a support declaration) refers to: the names it
/// uses (``ContextReferenceVisitor``) and the resources it names by literal.
struct ContextReferences: Hashable {
    var names: Set<String> = []
    /// `name` or `name.ext`, from `forResource:` (and `withExtension:` / `ofType:`) string literals.
    /// ``anyResource`` when the declaration reads a resource whose name is not a literal.
    var resources: Set<String> = []

    /// CL-2, SW-14 (E79): the entry of a read with a computed name, which
    /// ``TestContextBuilder`` spells as ``ContextMember/anyResource``.
    static let anyResource = "*"
}
