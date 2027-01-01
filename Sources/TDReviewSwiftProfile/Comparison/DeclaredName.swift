import SwiftParser
import SwiftSyntax
import TDReviewCore

/// D12: a declaration that a test's local may name.
struct DeclaredName: Hashable {
    enum Kind: Hashable {
        /// A function, or an enum case with associated values: its argument labels, `_` for none.
        case function(labels: [String])
        /// A property, or an enum case without associated values.
        case value
        case type
    }

    var name: String
    /// The type or extended type it is in (the last component of its name), `nil` at file scope.
    var container: String?
    var kind: Kind
    /// It, or a type around it, is `private` or `fileprivate`.
    var isPrivate: Bool
    /// The types a function is declared to return: `User` for `-> User?` and `-> [User]`, both for `-> (User, Store)`.
    var returned: [String] = []
    /// The enum that a case with associated values makes a value of.
    var caseOf: String?

    var isFunction: Bool {
        if case .function = kind {
            return true
        }
        return false
    }

    /// Every declaration of `source` at file scope or in a type, in source order, but no initializer, subscript or
    /// operator. An extension declares its members, not its type.
    static func all(in source: String) -> [Self] {
        let visitor = DeclaredNameVisitor(viewMode: .sourceAccurate)
        visitor.walk(Parser.parse(source: source))
        return visitor.names
    }

    /// Whether code outside its file can mean this declaration by `use`. No types are resolved: a receiver counts only
    /// when it is a type's name, and arguments only by their labels, any number of which may be left out.
    func canBe(_ use: CalledNames.Use, isTestCode: Bool) -> Bool {
        guard isTestCode || !isPrivate else {
            return false
        }
        // Written without a receiver: at file scope, or in the test's own suite or what it inherits from.
        let isBare = container == nil || isTestCode
        switch (use, kind) {
        case let (.call(arguments), .function(labels)):
            return isBare && Self.isWithin(arguments, labels)

        case (.call, .type), (.type, .type), (.value, .value):
            return isBare

        case let (.memberCall(arguments, receiver), .function(labels)):
            return isMember(of: receiver, isTestCode: isTestCode) && Self.isWithin(arguments, labels)

        case let (.memberCall(_, receiver), .type), let (.member(receiver), .value), let (.member(receiver), .function):
            return isMember(of: receiver, isTestCode: isTestCode)

        default:
            return false
        }
    }

    /// `Self` is the test's own suite, so what it names is in test code.
    private func isMember(of receiver: String?, isTestCode: Bool) -> Bool {
        container != nil && (receiver == nil || receiver == container || (receiver == "Self" && isTestCode))
    }

    /// `arguments` are `labels` in order, with some left out (defaults, trailing closures).
    private static func isWithin(_ arguments: [String], _ labels: [String]) -> Bool {
        var rest = arguments[...]
        for label in labels where label == rest.first {
            rest.removeFirst()
        }
        return rest.isEmpty
    }
}
