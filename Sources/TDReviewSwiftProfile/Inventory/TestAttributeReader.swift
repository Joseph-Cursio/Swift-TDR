import SwiftSyntax
import TDReviewCore

/// What a `@Test` or `@Suite` attribute says about its declaration.
struct AttributeFacts {
    /// Every trait argument as display text, silencing ones included, in source order
    /// (ID-1, D7), so a changed `.enabled(if:)` condition or a removed `.disabled` is a
    /// trait change.
    var traits: [String] = []
    /// SW-15, D4: `.disabled(...)` and `.enabled(if:)` traits.
    var silenceMarkers: [SilenceMarker] = []
    /// E141: the markers of the traits that keep the test from ever running.
    var switchedOffBy: [SilenceMarker] = []
    /// E147: a `.disabled(why)` whose argument may be the comment, which switches the test off, or the condition.
    var mayBeSwitchedOff = false
    /// D8: the `arguments:` collections, when parameterised.
    var arguments: ArgumentsFacts?
}

/// Splits `@Test("name", .trait, arguments: xs, ys)` into traits, silence markers and
/// argument collections (ID-1, ID-4, SW-15, D7, D8). The display-name string is not a
/// trait, and neither is `arguments:`. A silencing trait is both a trait (D7) and a
/// silence marker (D4).
enum TestAttributeReader {
    static func read(_ attribute: AttributeSyntax?) -> AttributeFacts {
        var facts = AttributeFacts()
        guard let arguments = attribute?.arguments?.as(LabeledExprListSyntax.self) else {
            return facts
        }
        var collections: [ExprSyntax] = []
        for argument in arguments {
            if argument.label?.text == "arguments" || !collections.isEmpty {
                // Everything from `arguments:` on is argument collections, not traits.
                collections.append(argument.expression)
            } else if argument.label == nil, argument.expression.is(StringLiteralExprSyntax.self) {
                continue
            } else {
                if let marker = silenceMarker(argument.expression) {
                    facts.silenceMarkers.append(marker)
                    if isAlwaysOff(argument.expression, marker: marker) {
                        facts.switchedOffBy.append(marker)
                    } else if mayBeOff(argument.expression, marker: marker) {
                        facts.mayBeSwitchedOff = true
                    }
                }
                facts.traits.append(BodyHasher.displayText(argument.expression))
            }
        }
        if !collections.isEmpty {
            facts.arguments = argumentsFacts(collections)
        }
        return facts
    }

    /// SW-15: `.disabled(…)`, `.enabled(if: …)` or `.enabled { … }`, optionally spelled
    /// through `ConditionTrait`.
    static func silenceMarker(_ expression: ExprSyntax) -> SilenceMarker? {
        let callee = expression.as(FunctionCallExprSyntax.self)?.calledExpression ?? expression
        guard let member = callee.as(MemberAccessExprSyntax.self) else {
            return nil
        }
        if let base = member.base, base.trimmedDescription != "ConditionTrait" {
            return nil
        }
        return SilenceMarker.forTraitName(member.declName.baseName.text)
    }

    /// E141: `.disabled()` and `.disabled("flaky")`, `.disabled(if: true)` and `.enabled(if: false)`. Any other
    /// argument may be a condition, such as a function's name or a trailing closure.
    private static func isAlwaysOff(_ expression: ExprSyntax, marker: SilenceMarker) -> Bool {
        guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil else {
            return false
        }
        if let condition = call.arguments.first(where: { $0.label?.text == "if" })?.expression {
            let literal = SyntaxQueries.unwrapParentheses(condition).as(BooleanLiteralExprSyntax.self)?.literal
            return literal?.tokenKind == .keyword(marker == .disabled ? .true : .false)
        }
        return marker == .disabled && call.arguments.allSatisfy { argument in
            argument.label?.text == "sourceLocation"
                || argument.label == nil && argument.expression.is(StringLiteralExprSyntax.self)
        }
    }

    /// E147: a `.disabled` that isn't plainly off but has neither an `if:` nor a closure: `.disabled(reason)` is off,
    /// `.disabled(isCI)` with a function's name isn't.
    private static func mayBeOff(_ expression: ExprSyntax, marker: SilenceMarker) -> Bool {
        guard marker == .disabled, let call = expression.as(FunctionCallExprSyntax.self) else { return false }
        return call.trailingClosure == nil
            && !call.arguments.contains { $0.label?.text == "if" || $0.expression.is(ClosureExprSyntax.self) }
    }

    /// D8: the collections' canonical text, the static case count, and a single array
    /// literal's element texts. D12: `arguments:` are canonicalised like expected values, so
    /// a trailing comma or `1_000` → `1000` is no change, and the element texts compare by
    /// canonical value too. A product that overflows `Int` is not static (D12: odd syntax
    /// never traps).
    static func argumentsFacts(_ collections: [ExprSyntax]) -> ArgumentsFacts {
        let text = collections.map { CanonicalText.of($0) }.joined(separator: " , ")
        let arrays = collections.compactMap { $0.as(ArrayExprSyntax.self) }
        var caseCount: Int?
        var caseValues: [String]?
        if arrays.count == collections.count {
            // Every collection is an array literal: one gives its count, several their product.
            caseCount = product(of: arrays.map(\.elements.count))
            if let only = arrays.first, arrays.count == 1 {
                caseValues = only.elements.map { CanonicalText.of($0.expression) }
            }
        } else if collections.count == 1, let zipped = zipCount(collections[0]) {
            caseCount = zipped
        }
        return ArgumentsFacts(
            text: text, caseCount: caseCount, caseValues: caseValues, cases: cases(collections, count: caseCount)
        )
    }

    /// The most cases that are listed one by one; two long lists make more pairs than anyone writes out.
    private static let maximumCases = 10_000

    /// E138: each case by its tokens. Not by canonical text, which takes `1` for `1.0`: a parameter can tell them
    /// apart. Every value of the first list runs with every value of the second; `zip` takes them side by side.
    private static func cases(_ collections: [ExprSyntax], count: Int?) -> [String]? {
        guard let count, count <= maximumCases else {
            return nil
        }
        if let zipped = collections.first?.as(FunctionCallExprSyntax.self) {
            let lists = zipped.arguments.compactMap { elementTokens($0.expression) }
            return lists.count == 2 ? zip(lists[0], lists[1]).map(pair) : nil
        }
        let lists = collections.compactMap(elementTokens)
        guard lists.count == collections.count else {
            return nil
        }
        switch lists.count {
        case 1:
            return lists[0]

        case 2:
            return lists[0].flatMap { first in lists[1].map { pair(first, $0) } }

        default:
            return nil
        }
    }

    private static func elementTokens(_ expression: ExprSyntax) -> [String]? {
        expression.as(ArrayExprSyntax.self)?.elements.map { BodyHasher.normalisedText($0.expression) }
    }

    /// As a tuple is written, since a list of tuples gives a test the same cases.
    private static func pair(_ first: String, _ second: String) -> String {
        "( \(first) , \(second) )"
    }

    /// The product of `counts`, or `nil` when it overflows `Int`.
    static func product(of counts: [Int]) -> Int? {
        var product = 1
        for count in counts {
            let (result, overflow) = product.multipliedReportingOverflow(by: count)
            guard !overflow else {
                return nil
            }
            product = result
        }
        return product
    }

    /// `zip([…], […])` of array literals: the shorter count.
    private static func zipCount(_ expression: ExprSyntax) -> Int? {
        guard let call = expression.as(FunctionCallExprSyntax.self),
              SyntaxQueries.calledName(call) == "zip",
              call.arguments.count == 2 else {
            return nil
        }
        let counts = call.arguments.compactMap { $0.expression.as(ArrayExprSyntax.self)?.elements.count }
        return counts.count == 2 ? counts.min() : nil
    }
}
