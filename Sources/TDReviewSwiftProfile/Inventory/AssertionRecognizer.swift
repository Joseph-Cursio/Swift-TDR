import SwiftSyntax
import TDReviewCore

/// One assertion call found in a body, before its position-dependent facts
/// (`conditionDepth`, `isConditional`, `isSwallowed`) are known.
struct RecognisedAssertion {
    /// The fact with `conditionDepth` 0 and `isConditional` and `isSwallowed` still `false`.
    var fact: AssertionFact
    /// D13: subtrees whose literals are not input literals: expected operands, messages,
    /// tolerances and source locations; every argument of an opaque call.
    var excludedFromInputs: [Syntax]
    /// D12: the call's own arguments and trailing closures; a `try?` inside them is not
    /// counted (`try #require(try? f())` is the safe form).
    var argumentRoots: [Syntax]
    /// D12: the name tokens of comparison operands that are a lone reference (`x` in
    /// `#expect(x == y)`), when no operand is a literal: an unpaired local there whose inline
    /// form is a single literal reads as that expected value.
    var wholeOperandReferences: [TokenSyntax] = []
    /// D12: the name token of a truth assertion's whole subject when it is a lone reference (`ok`
    /// in `#expect(ok)`): a comparison local there reads as its comparison.
    var wholeTruthSubjectReference: TokenSyntax?
    /// D12: the name token of a tolerance that is a lone reference (`tol` in `accuracy: tol`): a
    /// literal local there reads as its value.
    var wholeToleranceReference: TokenSyntax?
    /// D12, D13: the message arguments (comments, failure messages) and source locations. A use
    /// of a local inside them does not count.
    var messageRoots: [Syntax] = []
}

/// Maps Swift assertion forms onto ``AssertionFact`` (SW-16, D12).
enum AssertionRecognizer {
    private struct XCTForm {
        var relation: String
        var operandCount: Int
        var strength: AssertionFact.Strength = .expect
        /// `XCTAssert(cond)` / `XCTAssertTrue(cond)`: the condition is read like `#expect(cond)`.
        var readsCondition = false
    }

    /// SW-16: the `XCTAssert*` family, `XCTFail` and `XCTUnwrap`.
    private static let xctForms: [String: XCTForm] = [
        "XCTAssert": XCTForm(relation: "truth", operandCount: 1, readsCondition: true),
        "XCTAssertTrue": XCTForm(relation: "truth", operandCount: 1, readsCondition: true),
        "XCTAssertFalse": XCTForm(relation: "false", operandCount: 1),
        "XCTAssertEqual": XCTForm(relation: "==", operandCount: 2),
        "XCTAssertNotEqual": XCTForm(relation: "!=", operandCount: 2),
        "XCTAssertGreaterThan": XCTForm(relation: ">", operandCount: 2),
        "XCTAssertGreaterThanOrEqual": XCTForm(relation: ">=", operandCount: 2),
        "XCTAssertLessThan": XCTForm(relation: "<", operandCount: 2),
        "XCTAssertLessThanOrEqual": XCTForm(relation: "<=", operandCount: 2),
        "XCTAssertNil": XCTForm(relation: "nil", operandCount: 1),
        "XCTAssertNotNil": XCTForm(relation: "not-nil", operandCount: 1),
        "XCTAssertIdentical": XCTForm(relation: "identical", operandCount: 2),
        "XCTAssertNotIdentical": XCTForm(relation: "not-identical", operandCount: 2),
        "XCTAssertThrowsError": XCTForm(relation: "throws", operandCount: 1),
        "XCTAssertNoThrow": XCTForm(relation: "no-throw", operandCount: 1),
        "XCTFail": XCTForm(relation: "fail", operandCount: 0),
        "XCTUnwrap": XCTForm(relation: "not-nil", operandCount: 1, strength: .require),
    ]

    /// XCTest's functions of those names.
    static let xctestFunctions: Set<String> = Set(xctForms.keys.map(\.self))

    /// D12: names of unrecognised assertion-like calls start with one of these.
    private static let opaquePrefixes = ["assert", "expect", "verify", "check"]

    /// Labels that only locate a failure; never operands, never inputs.
    private static let locationLabels: Set<String> = ["sourceLocation", "file", "line", "fileID", "filePath", "column"]

    /// The assertion `node` is, or `nil`. Recognises `#expect` / `#require`, the
    /// `XCTAssert*` family, `XCTFail`, `XCTUnwrap`, `Issue.record`, and (as `opaque`) any
    /// other call or macro whose name starts with `assert`, `expect`, `verify` or `check`.
    ///
    /// With `locals`, each use of a test body's local reads as its placeholder `⟨id⟩` in the
    /// subject and in interpolations of expected values (D12).
    static func recognise(_ node: Syntax, locals: LocalBindingTable? = nil) -> RecognisedAssertion? {
        if let macro = node.asProtocol(FreestandingMacroExpansionSyntax.self) {
            return recogniseMacro(macro, locals: locals)
        }
        if let call = node.as(FunctionCallExprSyntax.self) {
            return recogniseCall(call, locals: locals)
        }
        return nil
    }

    /// Whether `node` is any assertion this recogniser knows, including opaque ones.
    static func isAssertion(_ node: Syntax) -> Bool {
        guard node.is(FunctionCallExprSyntax.self) || node.isProtocol(FreestandingMacroExpansionSyntax.self) else {
            return false
        }
        return recognise(node) != nil
    }

    // MARK: Swift Testing

    private static func recogniseMacro(
        _ macro: some FreestandingMacroExpansionSyntax,
        locals: LocalBindingTable?
    ) -> RecognisedAssertion? {
        let name = macro.macroName.text
        let roots = argumentRoots(
            arguments: macro.arguments,
            trailingClosure: macro.trailingClosure,
            additional: macro.additionalTrailingClosures
        )
        switch name {
        case "expect", "require":
            let strength: AssertionFact.Strength = name == "require" ? .require : .expect
            return swiftTestingAssertion(macro, kind: "#\(name)", strength: strength, roots: roots, locals: locals)

        default:
            guard isOpaqueName(name) else {
                return nil
            }
            return opaque(Syntax(macro), kind: "#\(name)", roots: roots)
        }
    }

    private static func swiftTestingAssertion(
        _ macro: some FreestandingMacroExpansionSyntax,
        kind: String,
        strength: AssertionFact.Strength,
        roots: [Syntax],
        locals: LocalBindingTable?
    ) -> RecognisedAssertion {
        var excluded: [Syntax] = []
        var messages: [Syntax] = []
        var shape = ConditionShape(relation: "truth", expected: [], subject: [])
        var conditionTaken = false
        for argument in macro.arguments {
            let label = argument.label?.text
            if label == "throws" {
                shape = throwsShape(argument.expression)
                conditionTaken = true
            } else if label == nil, !conditionTaken {
                shape = ConditionAnalyzer.shape(of: argument.expression)
                conditionTaken = true
            } else if label == "performing" {
                shape.subject.append([Syntax(argument.expression)])
            } else {
                // The comment, `sourceLocation:` and any other label: never operands, never inputs.
                excluded.append(Syntax(argument))
                messages.append(Syntax(argument))
            }
        }
        if let closure = macro.trailingClosure, shape.relation == "throws" || shape.relation == "no-throw" {
            shape.subject.append([Syntax(closure)])
        }
        // `#expect { … } throws: { error in … }`: the predicate closure is the expectation.
        for closure in macro.additionalTrailingClosures where closure.label.text == "throws" {
            shape.relation = "throws"
            shape.expected.append([ExprSyntax(closure.closure)])
        }
        excluded += shape.expected.flatMap { $0.map(Syntax.init) }
        return RecognisedAssertion(
            fact: fact(kind: kind, strength: strength, shape: shape, tolerance: nil, locals: locals),
            excludedFromInputs: excluded,
            argumentRoots: roots,
            wholeOperandReferences: shape.wholeOperandReferences,
            wholeTruthSubjectReference: shape.wholeTruthSubjectReference,
            messageRoots: messages
        )
    }

    /// `throws: E.self` expects that error; `throws: Never.self` expects no error.
    private static func throwsShape(_ expression: ExprSyntax) -> ConditionShape {
        if BodyHasher.normalisedText(expression) == "Never . self" {
            return ConditionShape(relation: "no-throw", expected: [], subject: [])
        }
        return ConditionShape(relation: "throws", expected: [[expression]], subject: [])
    }

    // MARK: Calls

    private static func recogniseCall(
        _ call: FunctionCallExprSyntax,
        locals: LocalBindingTable?
    ) -> RecognisedAssertion? {
        guard let name = SyntaxQueries.calledName(call) else {
            return nil
        }
        let roots = argumentRoots(
            arguments: call.arguments,
            trailingClosure: call.trailingClosure,
            additional: call.additionalTrailingClosures
        )
        if let form = xctForms[name] {
            return xctAssertion(call, name: name, form: form, roots: roots, locals: locals)
        }
        if name == "record",
           let member = call.calledExpression.as(MemberAccessExprSyntax.self),
           member.base?.trimmedDescription == "Issue" {
            // Swift Testing's counterpart of `XCTFail`: every argument is a message.
            let shape = ConditionShape(relation: "fail", expected: [], subject: [])
            return RecognisedAssertion(
                fact: fact(kind: "Issue.record", strength: .expect, shape: shape, tolerance: nil, locals: nil),
                excludedFromInputs: call.arguments.map(Syntax.init),
                argumentRoots: roots,
                messageRoots: call.arguments.map(Syntax.init)
            )
        }
        if isOpaqueName(name) || name.hasPrefix("XCTAssert") {
            return opaque(Syntax(call), kind: name, roots: roots)
        }
        return nil
    }

    private static func xctAssertion(
        _ call: FunctionCallExprSyntax,
        name: String,
        form: XCTForm,
        roots: [Syntax],
        locals: LocalBindingTable?
    ) -> RecognisedAssertion {
        var operands: [ExprSyntax] = []
        var excluded: [Syntax] = []
        var messages: [Syntax] = []
        var tolerance: String?
        var toleranceReference: TokenSyntax?
        for argument in call.arguments {
            if argument.label?.text == "accuracy" {
                // D12: a tolerance goes through the same placeholders, pairing and promotion.
                tolerance = CanonicalText.of(argument.expression, locals: locals, dropsEffects: true)
                toleranceReference = SyntaxQueries.unwrapParentheses(argument.expression)
                    .as(DeclReferenceExprSyntax.self)?.baseName
                excluded.append(Syntax(argument))
            } else if operands.count < form.operandCount, argument.label == nil {
                operands.append(argument.expression)
            } else {
                // Messages, `file:` and `line:`.
                excluded.append(Syntax(argument))
                messages.append(Syntax(argument))
            }
        }
        var shape: ConditionShape
        if form.readsCondition, let condition = operands.first {
            shape = ConditionAnalyzer.shape(of: condition)
        } else {
            shape = ConditionAnalyzer.operands(operands, relation: form.relation)
        }
        if form.relation == "throws" || form.relation == "no-throw" {
            shape.relation = form.relation
        }
        excluded += shape.expected.flatMap { $0.map(Syntax.init) }
        return RecognisedAssertion(
            fact: fact(kind: name, strength: form.strength, shape: shape, tolerance: tolerance, locals: locals),
            excludedFromInputs: excluded,
            argumentRoots: roots,
            wholeOperandReferences: shape.wholeOperandReferences,
            wholeTruthSubjectReference: shape.wholeTruthSubjectReference,
            wholeToleranceReference: toleranceReference,
            messageRoots: messages
        )
    }

    // MARK: Shared

    private static func isOpaqueName(_ name: String) -> Bool {
        opaquePrefixes.contains { name.hasPrefix($0) }
    }

    /// D12: an unrecognised assertion-like call; its whole canonical text is its identity, so a
    /// trailing comma or `1_000` → `1000` is no change, and any other edit is.
    private static func opaque(_ node: Syntax, kind: String, roots: [Syntax]) -> RecognisedAssertion {
        let fact = AssertionFact(
            kind: kind,
            strength: .expect,
            relation: AssertionPairComparison.opaqueRelation,
            expected: [],
            subject: CanonicalText.of(node),
            tolerance: nil,
            isConditional: false,
            isSwallowed: false
        )
        return RecognisedAssertion(
            fact: fact,
            excludedFromInputs: roots,
            argumentRoots: roots
        )
    }

    private static func argumentRoots(
        arguments: LabeledExprListSyntax,
        trailingClosure: ClosureExprSyntax?,
        additional: MultipleTrailingClosureElementListSyntax
    ) -> [Syntax] {
        var roots = [Syntax(arguments)]
        if let trailingClosure {
            roots.append(Syntax(trailingClosure))
        }
        roots += additional.map(Syntax.init)
        return roots
    }

    /// D12: expected values in canonical form; the subject in canonical form with literal values
    /// kept and every use of a local as its placeholder, so it can join the signature when
    /// there is no expected value. Interpolations in expected values get the same placeholders.
    private static func fact(
        kind: String,
        strength: AssertionFact.Strength,
        shape: ConditionShape,
        tolerance: String?,
        locals: LocalBindingTable?
    ) -> AssertionFact {
        var fact = AssertionFact(
            kind: kind,
            strength: strength,
            relation: shape.relation,
            expected: shape.expected.map { CanonicalText.expected($0, locals: locals) },
            subject: CanonicalText.subject(shape.subject, locals: locals),
            tolerance: tolerance,
            isConditional: false,
            isSwallowed: false
        )
        fact.subjectDefinition = CanonicalText.subject(shape.subject, locals: locals, abstractsLiterals: true)
        return fact
    }
}
