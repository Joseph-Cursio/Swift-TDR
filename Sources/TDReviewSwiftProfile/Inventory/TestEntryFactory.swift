import SwiftSyntax
import TDReviewCore

/// Where a test declaration sits, as the declaration visitor and the module-wide type
/// index know it.
struct TestDeclarationContext {
    var key: TestKey
    var file: String
    var span: LineSpan
    /// `swift-testing` or `xctest`.
    var framework: String
    /// SW-15, D4: markers from the `@Suite` traits of the test's type and its enclosing
    /// types, in any file of the target.
    var suiteSilence: SuiteSilence
    /// D4: `XCTSkip` / `XCTExpectFailure` occurrences in the setUp, setUpWithError or init of
    /// the test's type (and, for a class, its ancestors in the target).
    var setUpMarkers: [SilenceMarker] = []
    /// D4, D7: the `#if` clauses enclosing the declaration, outermost first (for an inherited
    /// XCTest identity, also those of the subclass and every intermediate class): one
    /// `conditional-compilation` marker each, `compiled-out` for one that can never be active,
    /// and the chain as traits.
    var enclosingClauses: [EnclosingIfClause] = []
    /// D15: the declaration sits inside `#if`, or an enclosing type has `@available`.
    var isConfigDependentByPlacement: Bool
}

/// Builds one ``InventoryEntry`` with every ID-1 field filled.
enum TestEntryFactory {
    /// D4: attribute and suite markers count once each; `#if` placement markers once per
    /// enclosing clause; setUp and body markers per occurrence. Emitted sorted, never
    /// collapsed to a set, so the core's multiset comparison sees a second `withKnownIssue`,
    /// `XCTSkipIf` or enclosing `#if` as added. D7: the `#if` clause chain joins the traits.
    static func entry(
        for function: FunctionDeclSyntax,
        body: CodeBlockSyntax,
        attribute: AttributeSyntax?,
        context: TestDeclarationContext
    ) -> InventoryEntry {
        var attributeFacts = TestAttributeReader.read(attribute)
        if var arguments = attributeFacts.arguments {
            TestParameterReader.add(function, body: body, to: &arguments)
            attributeFacts.arguments = arguments
        }
        let extracted = BodyFactsExtractor.extract(from: body, hasSyntaxErrors: function.hasError)
        let markers = deduplicated(attributeFacts.silenceMarkers + context.suiteSilence.markers)
            + EnclosingIfClause.markers(for: context.enclosingClauses)
            + context.setUpMarkers
            + extracted.silenceMarkers

        var flags: Set<RowFlag> = []
        // D15: `#if` around the declaration or in its body, or `@available`.
        if context.isConfigDependentByPlacement
            || extracted.containsIfConfig
            || TestSyntax.hasAvailability(function.attributes) {
            flags.insert(.configDependent)
        }
        // D16: the body calls `propertyCheck(`.
        if extracted.callsPropertyCheck {
            flags.insert(.randomisedInputs)
        }

        var entry = InventoryEntry(
            key: context.key,
            file: context.file,
            span: context.span,
            framework: context.framework,
            bodyHash: BodyHasher.hash(body),
            isEmptyBody: isEmpty(body),
            traits: attributeFacts.traits + context.enclosingClauses.map(\.displayText),
            silenceMarkers: markers.map(\.rawValue).sorted(),
            arguments: attributeFacts.arguments,
            body: extracted.facts,
            flags: flags
        )
        let isCompiledOut = context.enclosingClauses.contains(where: \.isCompiledOut)
        let compiledOut: [SilenceMarker] = isCompiledOut ? [.compiledOut] : []
        let switchedOffBy = attributeFacts.switchedOffBy + context.suiteSilence.switchedOffBy + compiledOut
        entry.switchedOffBy = deduplicated(switchedOffBy).map(\.rawValue).sorted()
        entry.mayBeSwitchedOff = attributeFacts.mayBeSwitchedOff || context.suiteSilence.mayBeSwitchedOff
        return entry
    }

    /// ID-1, D2: no tokens between the braces.
    static func isEmpty(_ body: CodeBlockSyntax) -> Bool {
        let braces: Set<SyntaxIdentifier> = [body.leftBrace.id, body.rightBrace.id]
        return body.tokens(viewMode: .sourceAccurate).allSatisfy { braces.contains($0.id) }
    }

    /// First occurrences only, in order.
    private static func deduplicated(_ markers: [SilenceMarker]) -> [SilenceMarker] {
        var seen: Set<SilenceMarker> = []
        return markers.filter { seen.insert($0).inserted }
    }
}
