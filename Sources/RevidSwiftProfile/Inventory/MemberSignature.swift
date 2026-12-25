import SwiftSyntax

/// D9 (#48): what tells a function from the others of its name, as far as its text shows: argument labels, parameter
/// types and `static`. A type's function takes the place of one with the same signature that it inherits; one with
/// another is an overload beside it.
struct MemberSignature: Hashable {
    private var labels: [String]
    private var types: [String]
    private var isStatic: Bool
    private var isOverride: Bool

    init(_ function: FunctionDeclSyntax) {
        let parameters = function.signature.parameterClause.parameters
        labels = parameters.map(\.firstName.text)
        types = parameters.map { BodyHasher.normalisedText($0.type) + ($0.ellipsis == nil ? "" : "...") }
        isStatic = TestSyntax.isStatic(function)
        isOverride = function.modifiers.contains { $0.name.tokenKind == .keyword(.override) }
    }

    /// Whether a subclass's or conforming type's function with this signature replaces the inherited one with `other`.
    /// An `override` may spell a type in another way.
    func replaces(_ other: Self) -> Bool {
        labels == other.labels && isStatic == other.isStatic && (isOverride || types == other.types)
    }
}
