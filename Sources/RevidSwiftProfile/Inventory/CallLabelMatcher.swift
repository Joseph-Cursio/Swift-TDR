import SwiftSyntax

/// E106: whether a call's argument labels can bind to a function's parameters, so that a bare
/// `name(…)` in a test is a call of the suite's helper and not of a same-named method the suite
/// inherits (XCTestCase's `wait(for:timeout:)` against a helper `wait(until:)`) or a function
/// another module declares.
///
/// The matching is Swift's, read conservatively: labelled arguments bind to parameters in order,
/// a parameter with a default may be skipped, a variadic parameter takes its labelled first
/// argument and the unlabelled ones after it (or none), a closure literal binds only to a parameter
/// of function type, the first trailing closure binds to the next parameter of function type
/// (SE-0286's forward scan: a defaulted one is skipped when a later function-typed parameter needs
/// an argument), and each labelled trailing closure to the next parameter of its label. Every
/// parameter left over needs a default or must be variadic. Labels cannot tell an overload by type
/// alone, so ``AssertionHelperQualifier`` also keeps out helpers named like an inherited XCTest
/// method. Whatever this reads as no match leaves the helper D9 support, as before E106.
enum CallLabelMatcher {
    /// A call's arguments, as matching reads them.
    struct Arguments: Hashable {
        var parenthesised: [Argument]
        var hasTrailingClosure: Bool
        /// Those of the trailing closures after the first.
        var closureLabels: [String]

        init(_ call: FunctionCallExprSyntax) {
            parenthesised = call.arguments.map { argument in
                Argument(label: argument.label.map(plain), isClosure: isClosure(argument.expression))
            }
            hasTrailingClosure = call.trailingClosure != nil
            closureLabels = call.additionalTrailingClosures.map { plain($0.label) }
        }
    }

    /// A function's parameters, as matching reads them.
    struct Parameters: Hashable {
        var all: [Parameter]

        init(_ signature: FunctionSignatureSyntax) {
            all = signature.parameterClause.parameters.map { parameter in
                Parameter(
                    label: parameter.firstName.tokenKind == .wildcard ? nil : plain(parameter.firstName),
                    hasDefault: parameter.defaultValue != nil,
                    isVariadic: parameter.ellipsis != nil,
                    isFunctionType: isFunctionType(parameter.type),
                    mayBeFunctionType: isFunctionType(parameter.type, orNamed: true)
                )
            }
        }

        /// The same, with each type that may be a function type read as one.
        var widened: Self {
            var copy = self
            for offset in all.indices {
                copy.all[offset].isFunctionType = all[offset].mayBeFunctionType
            }
            return copy
        }
    }

    /// One parenthesised argument, as matching reads it.
    struct Argument: Hashable {
        var label: String?
        var isClosure: Bool
    }

    /// One parameter, as matching reads it.
    struct Parameter: Hashable {
        /// The argument label, `nil` for `_`.
        var label: String?
        var hasDefault: Bool
        var isVariadic: Bool
        var isFunctionType: Bool
        /// Its type is a function type, or a name, which may stand for one.
        var mayBeFunctionType: Bool
    }

    /// Whether `call`'s arguments can bind to `signature`'s parameters.
    static func matches(_ call: FunctionCallExprSyntax, signature: FunctionSignatureSyntax) -> Bool {
        matches(Arguments(call), Parameters(signature))
    }

    /// The same for what was read of a call and a function before.
    static func matches(_ arguments: Arguments, _ declared: Parameters) -> Bool {
        let parameters = declared.all
        guard var next = bindLabelled(arguments.parenthesised, to: parameters) else {
            return false
        }
        if arguments.hasTrailingClosure {
            guard let index = trailingClosureTarget(in: parameters, from: next),
                  parameters[next..<index].allSatisfy({ $0.hasDefault || $0.isVariadic }) else {
                return false
            }
            next = index + 1
        }
        for label in arguments.closureLabels {
            guard let index = parameters[next...].firstIndex(where: { $0.label == label && $0.isFunctionType }),
                  parameters[next..<index].allSatisfy({ $0.hasDefault || $0.isVariadic }) else {
                return false
            }
            next = index + 1
        }
        return parameters[next...].allSatisfy { $0.hasDefault || $0.isVariadic }
    }

    /// SE-0286's forward scan for the unlabelled trailing closure: the first parameter of function
    /// type from `next`, skipping a defaulted one when a later function-typed parameter has no
    /// default.
    private static func trailingClosureTarget(in parameters: [Parameter], from next: Int) -> Int? {
        let candidates = parameters.indices[next...].filter { parameters[$0].isFunctionType }
        return candidates.first { index in
            !parameters[index].hasDefault
                || !candidates.contains { $0 > index && !parameters[$0].hasDefault && !parameters[$0].isVariadic }
        }
    }

    /// Binds the parenthesised arguments in order; the index of the first parameter left, or
    /// `nil` when an argument binds to nothing.
    private static func bindLabelled(_ arguments: [Argument], to parameters: [Parameter]) -> Int? {
        var argument = 0
        var next = 0
        while argument < arguments.count {
            guard next < parameters.count else {
                return nil
            }
            let parameter = parameters[next]
            let binds = arguments[argument].label == parameter.label
                && (!arguments[argument].isClosure || parameter.isFunctionType)
            if binds {
                argument += 1
                if parameter.isVariadic {
                    while argument < arguments.count, arguments[argument].label == nil {
                        argument += 1
                    }
                }
            } else if !(parameter.hasDefault || parameter.isVariadic) {
                return nil
            }
            next += 1
        }
        return next
    }

    /// A closure literal, possibly parenthesised.
    private static func isClosure(_ expression: ExprSyntax) -> Bool {
        if expression.is(ClosureExprSyntax.self) {
            return true
        }
        if let tuple = expression.as(TupleExprSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first,
           only.label == nil {
            return isClosure(only.expression)
        }
        return false
    }

    /// `() -> Void`, `@escaping (Int) -> Bool`, `(() -> Void)?` and the like; with `orNamed`, a name (`Body`) too.
    private static func isFunctionType(_ type: TypeSyntax, orNamed: Bool = false) -> Bool {
        if type.is(FunctionTypeSyntax.self) || orNamed && type.is(IdentifierTypeSyntax.self) {
            return true
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return isFunctionType(attributed.baseType, orNamed: orNamed)
        }
        if let optional = type.as(OptionalTypeSyntax.self) {
            return isFunctionType(optional.wrappedType, orNamed: orNamed)
        }
        if let optional = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return isFunctionType(optional.wrappedType, orNamed: orNamed)
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return isFunctionType(only.type, orNamed: orNamed)
        }
        return false
    }

    private static func plain(_ token: TokenSyntax) -> String {
        token.text.filter { $0 != "`" }
    }
}
