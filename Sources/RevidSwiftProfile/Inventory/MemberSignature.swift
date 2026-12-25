import SwiftSyntax

/// D9, E106 (#48): what tells a function from the others of its name, as far as its text shows: argument labels,
/// parameter types and `static`. A type's function takes the place of one with the same signature that it inherits;
/// one with another is an overload beside it.
struct MemberSignature: Hashable {
    private var labels: [String]
    private var types: [String]
    private var isStatic: Bool
    private var isOverride: Bool
    private var isAsync: Bool
    private var parameters: CallLabelMatcher.Parameters

    /// `(_:Int,by:Int)`.
    var spelled: String {
        "(" + zip(labels, types).map { $0 + ":" + $1 }.joined(separator: ",") + ")"
    }

    init(_ function: FunctionDeclSyntax) {
        let clause = function.signature.parameterClause.parameters
        labels = clause.map(\.firstName.text)
        types = clause.map { BodyHasher.normalisedText($0.type) + ($0.ellipsis == nil ? "" : "...") }
        isStatic = TestSyntax.isStatic(function)
        isOverride = function.modifiers.contains { $0.name.tokenKind == .keyword(.override) }
        isAsync = function.signature.effectSpecifiers?.asyncSpecifier != nil
        parameters = CallLabelMatcher.Parameters(function.signature)
    }

    /// Whether a subclass's or conforming type's function with this signature replaces the inherited one with `other`.
    /// An `override` may spell a type in another way.
    func replaces(_ other: Self) -> Bool {
        labels == other.labels && isStatic == other.isStatic && (isOverride || types == other.types)
    }

    /// Whether `call` fits the function: its arguments bind, and it waits for an `async` one.
    func accepts(_ call: BareCall) -> Bool {
        (!isAsync || call.isAwaited) && CallLabelMatcher.matches(call.arguments, parameters)
    }

    /// Whether `call` may be of the function: it fits, or it would if a parameter's type is a name for a function type
    /// (a typealias or a generic parameter).
    func mayAccept(_ call: BareCall) -> Bool {
        accepts(call)
            || (!isAsync || call.isAwaited) && CallLabelMatcher.matches(call.arguments, parameters.widened)
    }
}
