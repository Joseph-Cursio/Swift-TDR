import SwiftSyntax
import TDReviewCore

/// E148: reads the ``LiteralPlace`` of each input literal of a body, and the range that it is a bound of.
struct LiteralPlaceReader {
    /// Calls whose arguments are no input of the code under test.
    private static let unusedCalls: Set<String> = [
        "withKnownIssue", "XCTExpectFailure", "XCTSkip", "XCTSkipIf", "XCTSkipUnless", "print", "debugPrint", "NSLog",
        "os_log", "fatalError", "preconditionFailure", "assertionFailure", "sleep", "usleep", "nanosleep",
    ]
    /// Calls whose text, written as a literal, is none; what else they are told is.
    private static let describedCalls: Set<String> = ["confirmation", "precondition", "assert"]
    private static let logLevels: Set<String> = [
        "log", "trace", "debug", "info", "notice", "warning", "error", "critical", "fault",
    ]
    private static let libraries: Set<String> = [
        "Swift", "Foundation", "Darwin", "Glibc", "Testing", "XCTest", "Task", "Thread", "clock",
    ]
    /// What goes through the values of a range, as a `for` loop does.
    private static let loops: Set<String> = [
        "forEach", "map", "flatMap", "compactMap", "allSatisfy", "filter", "reduce", "enumerated", "reversed",
    ]

    private let body: CodeBlockSyntax
    /// The values of the locals that only messages of assertions use.
    private var unusedValues: [Range<AbsolutePosition>] = []

    init(body: CodeBlockSyntax, uses: LocalBindingUses, locals: LocalBindingTable) {
        self.body = body
        for (binding, nodes) in locals.literalInitializers() {
            let tokens = locals.useTokens(ofID: binding)
            if !tokens.isEmpty, tokens.allSatisfy({ uses.messageTokens.contains($0.id) }) {
                unusedValues += nodes.map { node in
                    node.positionAfterSkippingLeadingTrivia..<node.endPositionBeforeTrailingTrivia
                }
            }
        }
    }

    /// `ranges` are those of ``BodyFacts/inputLiterals`` in the body, parallel to them.
    func add(to facts: inout BodyFacts, ranges: [Range<AbsolutePosition>]) {
        for (index, range) in ranges.enumerated() {
            guard let token = body.token(at: range.lowerBound) else { continue }
            let literalRange = Self.literalRange(boundedBy: token)
            let place = unusedValues.contains { $0.contains(range.lowerBound) } ? .unused : place(of: token)
            facts.literalPlaces[index] = place == .code && literalRange?.isTried == true ? .loop : place
            facts.literalRanges[index] = literalRange
        }
    }

    private func place(of token: TokenSyntax) -> LiteralPlace {
        var current = Syntax(token)
        var label: String?
        while current.id != body.id, let parent = current.parent {
            if let argument = current.as(LabeledExprSyntax.self) {
                label = argument.label?.text
            } else if let closure = current.as(ClosureExprSyntax.self) {
                // The code of a closure in a condition is no condition, nor is the code inside a known issue its
                // argument; `matching:` and `when:` are.
                return Self.isFilterOfKnownIssue(closure) ? .unused : .code
            } else if current.is(LabeledExprListSyntax.self), Self.isUnused(token, label: label, in: parent) {
                return .unused
            } else if current.is(InitializerClauseSyntax.self), parent.is(OptionalBindingConditionSyntax.self)
                || parent.is(MatchingPatternConditionSyntax.self) {
                return .code
            } else if Self.isFallback(current) {
                return .fallback
            }
            if parent.is(ConditionElementListSyntax.self) || parent.is(WhereClauseSyntax.self) { return .condition }
            if let loop = parent.as(ForStmtSyntax.self), loop.pattern.is(WildcardPatternSyntax.self),
               loop.sequence.id == current.id {
                return .unused
            }
            current = parent
        }
        return .code
    }

    private static func isFallback(_ node: Syntax) -> Bool {
        guard let elements = node.parent?.as(ExprListSyntax.self).map(Array.init),
              let position = elements.firstIndex(where: { $0.id == node.id }), position > 0 else {
            return false
        }
        return elements[position - 1].as(BinaryOperatorExprSyntax.self)?.operator.text == "??"
    }

    private static func isUnused(_ token: TokenSyntax, label: String?, in node: Syntax) -> Bool {
        guard let call = node.as(FunctionCallExprSyntax.self), let name = SyntaxQueries.calledName(call) else {
            return false
        }
        let receiver = call.calledExpression.as(MemberAccessExprSyntax.self).map { names(in: $0.base) }
        switch label {
        case "count" where name == "propertyCheck":
            return true

        case "named" where name == "Attachment" || ["Attachment", "XCTContext"].contains(receiver?.last):
            return true

        case "description" where ["XCTestExpectation", "expectation"].contains(name):
            return true

        case "timeout" where name == "wait" || name == "fulfillment" || name.hasPrefix("waitFor")
            || name.hasPrefix("waitUntil"):
            return true

        default:
            if let receiver, !receiver.suffix(1).contains(where: { libraries.contains($0) || $0.hasSuffix("Clock") }) {
                return logLevels.contains(name) && receiver.contains(where: isLogger)
            }
            return unusedCalls.contains(name)
                || (describedCalls.contains(name) && token.parent?.is(StringLiteralExprSyntax.self) == true)
        }
    }

    /// `Logger`, `network` for `Logger.network`; `ContinuousClock` for `ContinuousClock()`.
    private static func names(in receiver: ExprSyntax?) -> [String] {
        guard let receiver else { return [] }
        if let call = receiver.as(FunctionCallExprSyntax.self) { return names(in: call.calledExpression) }
        let name = SyntaxQueries.name(of: receiver)
        return names(in: receiver.as(MemberAccessExprSyntax.self)?.base) + [name].compactMap(\.self)
    }

    /// `logger.info(…)`, `Log.error(…)`, `networkLogger.debug(…)`.
    private static func isLogger(_ receiver: String) -> Bool {
        ["log", "logger"].contains(receiver.lowercased()) || receiver.hasSuffix("Logger") || receiver.hasSuffix("Log")
    }

    private static func isFilterOfKnownIssue(_ closure: ClosureExprSyntax) -> Bool {
        let filters = ["matching", "when", "issueMatcher"]
        let (label, call) = if let element = closure.parent?.as(MultipleTrailingClosureElementSyntax.self) {
            (Optional(element.label.text), element.parent?.parent)
        } else if let argument = closure.parent?.as(LabeledExprSyntax.self) {
            (argument.label?.text, argument.parent?.parent)
        } else {
            (nil, nil)
        }
        let name = call?.as(FunctionCallExprSyntax.self).flatMap(SyntaxQueries.calledName)
        return label.map(filters.contains) == true && ["withKnownIssue", "XCTExpectFailure"].contains(name ?? "")
    }

    // MARK: Ranges

    /// The range of two integer literals that the literal starting with `token` is a bound of.
    private static func literalRange(boundedBy token: TokenSyntax) -> LiteralRange? {
        guard let literal = token.parent, let list = literal.parent?.as(ExprListSyntax.self) else { return nil }
        let elements = Array(list)
        guard let position = elements.firstIndex(where: { $0.id == literal.id }) else { return nil }
        for middle in [position - 1, position + 1] where middle > 0 && middle < elements.count - 1 {
            guard let sign = elements[middle].as(BinaryOperatorExprSyntax.self)?.operator.text,
                  let lower = integer(elements[middle - 1]), let upper = integer(elements[middle + 1]),
                  let bounds = SwappedInputs.range(lower, sign, upper) else {
                continue
            }
            return LiteralRange(bounds: bounds, isTried: elements.count == 3 && isTried(list.parent))
        }
        return nil
    }

    private static func integer(_ expression: ExprSyntax) -> Int? {
        if let negative = expression.as(PrefixOperatorExprSyntax.self), negative.operator.text == "-" {
            return SyntaxQueries.integerValue(negative.expression).map { -$0 }
        }
        return SyntaxQueries.integerValue(expression)
    }

    /// `range` is what a `for` loop goes through, or is written `(1...3).forEach`.
    private static func isTried(_ range: Syntax?) -> Bool {
        guard let range else { return false }
        if let loop = range.parent?.as(ForStmtSyntax.self) { return loop.sequence.id == range.id }
        // ( range ) . forEach: the range, its argument, the list of one, and the parentheses.
        let parentheses = range.parent?.parent?.parent?.as(TupleExprSyntax.self)
        let name = parentheses?.parent?.as(MemberAccessExprSyntax.self)?.declName.baseName.text
        return name.map(loops.contains) == true
    }
}
