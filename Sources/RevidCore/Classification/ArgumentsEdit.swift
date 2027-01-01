/// E138: what an edit of the written-out `arguments:` did to a test, beyond "its input changed" (D8).
enum ArgumentsEdit {
    /// `comparison` as it reads once the two lists of cases are compared:
    /// - Every old case still runs with the same value, body, traits and test code: the test can't have become weaker,
    ///   so added cases read `stricter`, and the same cases in another order structural.
    /// - A case went, or can't be counted, beside an assertion that reads `stricter`: `changed`. The assertion says
    ///   nothing about the values that are no longer tried.
    static func read(
        _ comparison: BodyComparison,
        base: InventoryEntry,
        head: InventoryEntry,
        delta: CaseDelta?,
        supportMayDiffer: Bool
    ) -> BodyComparison {
        guard let old = base.arguments, old.text != head.arguments?.text else { return comparison }
        if !supportMayDiffer, case .counted(let added, 0)? = delta, runsTheSame(base: base, head: head) {
            return added == 0
                ? BodyComparison(kind: .structural, direction: nil, reasons: ["cases reordered"])
                : BodyComparison(kind: .input, direction: .stricter, reasons: ["cases added"])
        }
        guard comparison.kind == .assertive, comparison.direction == .stricter else { return comparison }
        if case .counted(_, 0)? = delta { return comparison }
        var read = comparison
        read.direction = .changed
        read.reasons.append("arguments changed")
        return read
    }

    /// Whether a case written the same at both revisions does the same: the parameters it is given to, the body, the
    /// traits, what the test reaches in its target's test code and what its file imports are as they were.
    private static func runsTheSame(base: InventoryEntry, head: InventoryEntry) -> Bool {
        guard let parameters = base.arguments?.parameters, parameters == head.arguments?.parameters else {
            return false
        }
        return base.bodyHash == head.bodyHash && base.foldedBodyHash == head.foldedBodyHash
            && base.traits.sorted() == head.traits.sorted()
            && base.key.module == head.key.module && base.imports == head.imports
            && SupportReachChange.differences(base: base, head: head).isEmpty
    }
}
