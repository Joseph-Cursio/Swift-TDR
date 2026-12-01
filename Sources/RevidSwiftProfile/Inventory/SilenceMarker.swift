/// SW-15, D4, D5: the canonical silence-marker strings the Swift profile reports in
/// ``InventoryEntry/silenceMarkers``. The core compares them as opaque strings.
enum SilenceMarker: String, CaseIterable {
    /// `.disabled(...)` on the test or on the `@Suite` of its type or an enclosing type, in
    /// any file of the target (D4).
    case disabled
    /// `.enabled(if:)` (or the closure form of `.enabled`) on the test or an enclosing `@Suite`.
    case enabledIf = "enabled-if"
    /// A `withKnownIssue` call in the body. One per occurrence (D4).
    case withKnownIssue = "with-known-issue"
    /// `withKnownIssue(isIntermittent: true)`; reported together with ``withKnownIssue``.
    case withKnownIssueIntermittent = "with-known-issue-intermittent"
    /// `XCTSkip`, `XCTSkipIf` or `XCTSkipUnless` anywhere in the body, or in the class's
    /// (or an ancestor's) `setUp` / `setUpWithError` / `init` (D4). One per occurrence.
    case xctSkip = "xctskip"
    /// An `XCTExpectFailure` call in the body or in a `setUp` / `init` (D4). One per occurrence.
    case xctExpectFailure = "xctexpectfailure"
    /// D5: a loop whose body holds an assertion and an early exit.
    case retryLoop = "retry-loop"
    /// D4: one occurrence per `#if` clause enclosing the test declaration, so newly nesting a
    /// test in another `#if` reads Silenced, even inside a file already wrapped in `#if`.
    case conditionalCompilation = "conditional-compilation"
    /// D4: an enclosing clause can never be active (`#if false`, `#if 0`, the `#else` of
    /// `#if true`), so changing `#if DEBUG` to `#if false` reads Silenced.
    case compiledOut = "compiled-out"

    /// The marker a condition trait such as `.disabled("flaky")` or `.enabled(if: x)` stands
    /// for, or `nil` when the expression is not a silencing trait.
    static func forTraitName(_ name: String) -> Self? {
        switch name {
        case "disabled": .disabled
        case "enabled": .enabledIf
        default: nil
        }
    }
}
