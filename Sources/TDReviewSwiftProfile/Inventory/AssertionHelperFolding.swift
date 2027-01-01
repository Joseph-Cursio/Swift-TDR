import SwiftSyntax
import TDReviewCore

/// E106 (CL-3, D4, D15): one test's entry with the assertion helpers both revisions agree on
/// counted in its body.
///
/// CL-3's facts come from a composite body: the helpers' declarations, sorted by suite path and
/// name and each once however often the test calls it, prepended to the test's own statements,
/// then read by ``BodyFactsExtractor`` like any body. Prepending keeps the test's early-exit count
/// (returns before its last assertion of its own) and its lexical scope: a `let` or `var` the test
/// declares is not in scope inside a helper, so it cannot capture a helper's name (a local function
/// would be, so a caller declaring one with a name the helper uses disqualifies the helper,
/// ``AssertionHelperQualifier``). Each helper's locals are named `Suite.name::local` in the facts,
/// so D12's name pairing never pairs locals of two different helpers. A helper's own returns before
/// its last assertion are early exits, and its declaration adds no condition depth, so a helper's
/// facts read as the same code inlined would. The call site's context is not lifted: a
/// `guard … return` before a call is no early exit of the helper's assertions.
///
/// ``InventoryEntry/bodyHash`` and ``InventoryEntry/isEmptyBody`` stay the test's own (ID-5, D2,
/// D6); the helpers' silence markers join the test's (D4); a helper under `#if` or `@available`
/// makes the test `config-dependent` (D15); and the entry carries `folded-helper`.
enum AssertionHelperFolding {
    /// `entry` with ``InventoryEntry/fold`` set for `helpers` (non-empty) and the flags and markers
    /// they bring. `function` and `body` are the test's declaration (for an inherited XCTest
    /// identity, the declaring method's). `asserting` are the other functions that hold an assertion and that the test
    /// or a helper names (E139).
    static func folded(
        _ entry: InventoryEntry,
        function: FunctionDeclSyntax,
        body: CodeBlockSyntax,
        helpers unsorted: [AssertionHelperCandidate],
        asserting: [String: AssertingFunction] = [:]
    ) -> InventoryEntry {
        let helpers = unsorted.sorted { $0.id < $1.id }
        let composite = compositeBody(of: body, helpers: helpers)
        let extracted = BodyFactsExtractor.extract(
            from: composite.block,
            hasSyntaxErrors: function.hasError || helpers.map(\.declaration.function).contains(where: \.hasError),
            bindingLabels: composite.labels,
            assertingFunctions: Set(asserting.keys)
        )
        let markers = helpers.flatMap { $0.silenceMarkers.map(\.rawValue) }
        var updated = entry
        updated.silenceMarkers = (entry.silenceMarkers + markers).sorted()
        updated.flags.insert(.foldedHelper)
        if helpers.contains(where: \.isConfigDependent) {
            updated.flags.insert(.configDependent)
        }
        let lines = helpers.map { $0.id.spelled + "\t" + $0.declaration.fullText }
        updated.fold = AssertionFold(
            helpers: helpers.map { helper in
                FoldedHelper(
                    name: helper.id.spelled,
                    file: helper.declaration.file,
                    span: helper.declaration.span,
                    textHash: ContentHash.sha256(helper.declaration.fullText)
                )
            },
            hash: ContentHash.sha256(([entry.bodyHash] + lines).joined(separator: "\n")),
            body: extracted.facts,
            silenceMarkers: markers
        )
        updated.fold?.assertingFunctions = asserting
        return updated
    }

    /// E139: `entry` with the calls of `asserting` read as assertions, and no helper folded. Its hash stays the test's
    /// own, since an edit of such a function is one of test support (D9).
    static func readingCalls(
        _ entry: InventoryEntry, function: FunctionDeclSyntax, asserting: [String: AssertingFunction]
    ) -> InventoryEntry {
        guard let body = function.body, !asserting.isEmpty else {
            return entry
        }
        let extracted = BodyFactsExtractor.extract(
            from: body, hasSyntaxErrors: function.hasError, assertingFunctions: Set(asserting.keys)
        )
        var updated = entry
        updated.fold = AssertionFold(helpers: [], hash: entry.bodyHash, body: extracted.facts)
        updated.fold?.assertingFunctions = asserting
        return updated
    }

    /// The helpers' declarations, then the test's statements, as one block; and the range each
    /// helper's declaration takes in it, labelled with its spelled name.
    static func compositeBody(
        of body: CodeBlockSyntax, helpers: [AssertionHelperCandidate]
    ) -> (block: CodeBlockSyntax, labels: [BindingLabel]) {
        let declarations = helpers.map { helper in
            CodeBlockItemSyntax(item: .decl(DeclSyntax(helper.declaration.function.detached)))
        }
        let block = CodeBlockSyntax(statements: CodeBlockItemListSyntax(declarations + body.statements.map(\.detached)))
        let labels = zip(block.statements, helpers).map { item, helper in
            BindingLabel(range: item.position..<item.endPosition, label: helper.id.spelled)
        }
        return (block, labels)
    }
}
