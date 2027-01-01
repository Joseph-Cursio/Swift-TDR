import SwiftSyntax
import TDReviewCore

/// What one walk of a test body yields: the CL-3 facts plus the body-level silence
/// markers and flag inputs.
struct ExtractedBody {
    var facts: BodyFacts
    /// SW-15 markers found in the body, one per occurrence, in source order (D4).
    var silenceMarkers: [SilenceMarker]
    /// D16: the body calls `propertyCheck(`.
    var callsPropertyCheck: Bool
    /// D15: the body contains `#if`.
    var containsIfConfig: Bool
}

/// Walks one test body in source order and extracts ``BodyFacts`` (SW-16, SW-16a, D12,
/// D13, D16) and the body's silence markers (SW-15, D4, D5).
///
/// Assertions inside closures and nested functions count; `return`s inside them do not.
/// Literals are recorded in canonical form (``CanonicalText``). Every local binding is
/// recorded with its definition, and each use of a local in an assertion subject, in an
/// interpolation of an expected value or of an input literal reads as its placeholder
/// (``LocalBindingTable``, D12 binding pairing).
final class BodyFactsExtractor: SyntaxVisitor {
    private static let skipNames: Set<String> = ["XCTSkip", "XCTSkipIf", "XCTSkipUnless"]

    private let body: CodeBlockSyntax
    private let locals: LocalBindingTable
    private var assertions: [(fact: AssertionFact, position: AbsolutePosition)] = []
    private var excludedRoots: Set<SyntaxIdentifier> = []
    private var argumentRoots: Set<SyntaxIdentifier> = []
    private var returnPositions: [AbsolutePosition] = []
    private var tryOptionalCount = 0
    private var inputLiterals: [String] = []
    /// The source range of each input literal, parallel to ``inputLiterals``.
    private var inputLiteralRanges: [Range<AbsolutePosition>] = []
    /// D12: how the assertions use the locals.
    private var bindingUses = LocalBindingUses()
    private var trialBudgets: [Int?] = []
    private var markers: [SilenceMarker] = []
    private var callsPropertyCheck = false
    private var containsIfConfig = false
    /// E106: stretches whose bindings are named `label::name`.
    private let bindingLabels: [BindingLabel]
    /// E106: the folded helpers of a composite body.
    private var foldedHelpers: FoldedHelperExits
    /// E139: the test target's functions that hold an assertion.
    private let assertingFunctions: Set<String>

    private init(body: CodeBlockSyntax, bindingLabels: [BindingLabel], assertingFunctions: Set<String>) {
        self.body = body
        self.assertingFunctions = assertingFunctions
        self.locals = LocalBindingTable.resolve(in: body)
        self.bindingLabels = bindingLabels
        self.foldedHelpers = FoldedHelperExits(body: body, labels: bindingLabels)
        super.init(viewMode: .sourceAccurate)
    }

    /// Extracts the facts of `body`. `hasSyntaxErrors` is the declaration's own parse state (D12).
    /// E106: a binding declared inside one of `bindingLabels` is named `label::name`.
    /// E139: a statement that calls one of `assertingFunctions` is an assertion.
    static func extract(
        from body: CodeBlockSyntax,
        hasSyntaxErrors: Bool,
        bindingLabels: [BindingLabel] = [],
        assertingFunctions: Set<String> = []
    ) -> ExtractedBody {
        let extractor = Self(body: body, bindingLabels: bindingLabels, assertingFunctions: assertingFunctions)
        extractor.walk(body)
        return extractor.result(hasSyntaxErrors: hasSyntaxErrors || body.hasError)
    }

    private func result(hasSyntaxErrors: Bool) -> ExtractedBody {
        var facts = BodyFacts(
            assertions: assertions.map(\.fact),
            tryOptionalCount: tryOptionalCount,
            earlyExitCount: earlyExits(before: assertions.filter { assertion in
                assertion.fact.relation != AssertionPairComparison.helperCallRelation
            }),
            inputLiterals: inputLiterals,
            trialBudgets: trialBudgets,
            hasSyntaxErrors: hasSyntaxErrors,
            bindings: bindingFacts()
        )
        facts.earlyExitsBeforeCalls = earlyExits(before: assertions)
        facts.literalReads = bindingUses.literalReads(locals: locals)
        LiteralPlaceReader(body: body, uses: bindingUses, locals: locals).add(to: &facts, ranges: inputLiteralRanges)
        return ExtractedBody(
            facts: facts,
            silenceMarkers: markers,
            callsPropertyCheck: callsPropertyCheck,
            containsIfConfig: containsIfConfig
        )
    }

    /// SW-16a: the returns before the last of `assertions`, and in each folded helper before its own last one.
    private func earlyExits(before assertions: [(fact: AssertionFact, position: AbsolutePosition)]) -> Int {
        let positions = assertions.map(\.position)
        let own = positions.last.map { last in returnPositions.count { $0 < last } } ?? 0
        return own + foldedHelpers.earlyExits(assertions: positions)
    }

    /// D12, D13: the bindings, with the initializer literals that read as expected values.
    private func bindingFacts() -> [LocalBindingFact] {
        let facts = bindingUses.facts(locals: locals, inputLiteralRanges: inputLiteralRanges)
        guard !bindingLabels.isEmpty else {
            return facts
        }
        let positions = Dictionary(zip(locals.ids, locals.bindings.map(\.position))) { first, _ in first }
        return facts.map { fact in
            guard let position = positions[fact.id],
                  let label = bindingLabels.first(where: { $0.range.contains(position) }) else {
                return fact
            }
            var labelled = fact
            labelled.name = label.label + "::" + fact.name
            return labelled
        }
    }

    // MARK: Assertions and calls

    override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
        recordAssertion(Syntax(node))
        return .visitChildren
    }

    override func visit(_ node: MacroExpansionDeclSyntax) -> SyntaxVisitorContinueKind {
        recordAssertion(Syntax(node))
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if !recordAssertion(Syntax(node)) {
            readSpecialCall(node)
        }
        return .visitChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        // SW-15: `throw XCTSkip(...)`, `try XCTSkipIf(...)`, `try XCTSkipUnless(...)`.
        if Self.skipNames.contains(node.baseName.text) {
            markers.append(.xctSkip)
        }
        return .visitChildren
    }

    // MARK: Control flow

    override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
        // SW-16a, D12: `try?` counts unless it is inside an assertion's own arguments, or inside a
        // `defer` (cleanup that runs after the assertions).
        let isCleanup = SyntaxQueries.hasAncestor(of: node, below: body) { ancestor, _ in
            ancestor.is(DeferStmtSyntax.self)
        }
        if node.questionOrExclamationMark?.tokenKind == .postfixQuestionMark,
           !isInside(node, argumentRoots), !isCleanup {
            tryOptionalCount += 1
        }
        return .visitChildren
    }

    override func visit(_ node: ReturnStmtSyntax) -> SyntaxVisitorContinueKind {
        if !SyntaxQueries.isInsideClosureOrFunction(node, below: body) {
            returnPositions.append(node.position)
        } else {
            foldedHelpers.record(node)
        }
        return .visitChildren
    }

    override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
        checkRetryLoop(node.body)
        return .visitChildren
    }

    override func visit(_ node: WhileStmtSyntax) -> SyntaxVisitorContinueKind {
        checkRetryLoop(node.body)
        return .visitChildren
    }

    override func visit(_ node: RepeatStmtSyntax) -> SyntaxVisitorContinueKind {
        checkRetryLoop(node.body)
        return .visitChildren
    }

    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        containsIfConfig = true
        if let condition = node.condition {
            excludedRoots.insert(condition.id)
        }
        return .visitChildren
    }

    // MARK: Literals (D13)

    override func visit(_ node: IntegerLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        recordLiteral(node)
    }

    override func visit(_ node: FloatLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        recordLiteral(node)
    }

    override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        recordLiteral(node)
    }

    override func visit(_ node: BooleanLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        recordLiteral(node)
    }

    override func visit(_ node: NilLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        recordLiteral(node)
    }

    override func visit(_ node: RegexLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        recordLiteral(node)
    }

    override func visit(_ node: PrefixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        SyntaxQueries.isNegativeNumber(ExprSyntax(node)) ? recordLiteral(node) : .visitChildren
    }

    /// D13: `.small` and `Size.small` are input literals; a call's callee is not.
    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        SyntaxQueries.isMemberLiteral(ExprSyntax(node)) ? recordLiteral(node) : .visitChildren
    }

    /// D12, D13: `"a" + "b"` of string literals is one literal.
    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        guard CanonicalText.isStringConcatenation([ExprSyntax(node)]) else {
            return .visitChildren
        }
        return recordLiteral(node, text: CanonicalText.expected([ExprSyntax(node)], locals: locals))
    }

    // MARK: Helpers

    /// Records `node` when it is an assertion; returns whether it was.
    @discardableResult
    private func recordAssertion(_ node: Syntax) -> Bool {
        guard let recognised = AssertionRecognizer.recognise(node, locals: locals)
            ?? AssertionRecognizer.helperCall(node, names: assertingFunctions, locals: locals) else {
            return false
        }
        // `#expect(verifySignature(data))`: an assertion-like name used as a value inside
        // another assertion's arguments is that assertion's subject, not an assertion.
        if recognised.fact.relation == AssertionPairComparison.opaqueRelation, isDirectArgument(node) {
            return false
        }
        var fact = recognised.fact
        AssertionContext.place(&fact, at: node, in: body, transparent: foldedHelpers.declarations)
        assertions.append((fact, node.position))
        bindingUses.record(recognised, locals: locals)
        excludedRoots.formUnion(recognised.excludedFromInputs.map(\.id))
        argumentRoots.formUnion(recognised.argumentRoots.map(\.id))
        return true
    }

    /// SW-15 `withKnownIssue` / `XCTExpectFailure`, and D16 `propertyCheck`.
    private func readSpecialCall(_ call: FunctionCallExprSyntax) {
        switch SyntaxQueries.calledName(call) {
        case "withKnownIssue":
            markers.append(.withKnownIssue)
            let isIntermittent = call.arguments.contains { argument in
                argument.label?.text == "isIntermittent"
                    && argument.expression.as(BooleanLiteralExprSyntax.self)?.literal.tokenKind == .keyword(.true)
            }
            if isIntermittent {
                markers.append(.withKnownIssueIntermittent)
            }

        case "XCTExpectFailure":
            markers.append(.xctExpectFailure)

        case "propertyCheck":
            callsPropertyCheck = true
            let count = call.arguments.first { $0.label?.text == "count" }
            trialBudgets.append(count.flatMap { SyntaxQueries.integerValue($0.expression) })

        default:
            break
        }
    }

    /// D5: a loop whose body holds an assertion and a `break`, `return` or `continue`
    /// that belongs to the loop (not to a closure, nested function, or a `switch`).
    private func checkRetryLoop(_ loopBody: CodeBlockSyntax) {
        let skipsNestedCode: (Syntax) -> Bool = { node in
            node.is(ClosureExprSyntax.self) || node.is(FunctionDeclSyntax.self)
        }
        let hasExit = SyntaxQueries.contains(in: loopBody, skipping: skipsNestedCode) { node in
            if node.is(ReturnStmtSyntax.self) || node.is(ContinueStmtSyntax.self) {
                return true
            }
            guard let breakStatement = node.as(BreakStmtSyntax.self) else {
                return false
            }
            return breakStatement.label != nil || !SyntaxQueries.breaksOutOfSwitch(breakStatement, below: loopBody)
        }
        guard hasExit else {
            return
        }
        if SyntaxQueries.contains(in: loopBody, where: AssertionRecognizer.isAssertion) {
            markers.append(.retryLoop)
        }
    }

    private func recordLiteral(_ node: some ExprSyntaxProtocol, text: String? = nil) -> SyntaxVisitorContinueKind {
        if !isInside(node, excludedRoots) {
            inputLiterals.append(text ?? CanonicalText.of(node, locals: locals))
            inputLiteralRanges.append(node.positionAfterSkippingLeadingTrivia..<node.endPositionBeforeTrailingTrivia)
        }
        // A string's interpolations and a negative number's digits are part of this literal.
        return .skipChildren
    }

    /// Inside an assertion's argument list without a closure in between.
    private func isDirectArgument(_ node: Syntax) -> Bool {
        var current = node
        while current.id != body.id, let parent = current.parent {
            if parent.is(ClosureExprSyntax.self) {
                return false
            }
            if argumentRoots.contains(parent.id) {
                return true
            }
            current = parent
        }
        return false
    }

    private func isInside(_ node: some SyntaxProtocol, _ roots: Set<SyntaxIdentifier>) -> Bool {
        if roots.contains(node.id) {
            return true
        }
        return SyntaxQueries.hasAncestor(of: node, below: body) { ancestor, _ in roots.contains(ancestor.id) }
    }
}
