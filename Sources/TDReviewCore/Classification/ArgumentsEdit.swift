/// E138: what an edit of the written-out `arguments:` did to a test, beyond "its input changed" (D8).
enum ArgumentsEdit {
    /// `comparison` as it reads once the two lists of cases are compared:
    /// - Every old case still runs with the same value, body, traits and test code: the test can't have become weaker,
    ///   so added cases read `stricter`, and the same cases in another order structural.
    /// - A case went, or can't be counted, beside an assertion that reads `stricter`: `changed`. The assertion says
    ///   nothing about the values that are no longer tried.
    ///
    /// The reasons of any but the first kind name the cases that went and came (E143), each as `spelled` has it.
    static func read(
        _ comparison: BodyComparison,
        base: InventoryEntry,
        head: InventoryEntry,
        supportMayDiffer: Bool,
        spelled: (String) -> String
    ) -> BodyComparison {
        guard let old = base.arguments, old.text != head.arguments?.text else { return comparison }
        let delta = StaticCaseDelta.between(base: old, head: head.arguments)
        if !supportMayDiffer, case .counted(let added, 0)? = delta, runsTheSame(base: base, head: head) {
            return added == 0
                ? BodyComparison(kind: .structural, direction: nil, reasons: ["cases reordered"])
                : BodyComparison(kind: .input, direction: .stricter, reasons: ["cases added"])
        }
        var read = comparison
        if comparison.kind == .assertive, comparison.direction == .stricter, !keepsEveryCase(delta) {
            read.direction = .changed
            read.reasons.append("arguments changed")
        }
        read.reasons += caseReasons(base: old, head: head.arguments, spelled: spelled)
        return read
    }

    private static func keepsEveryCase(_ delta: CaseDelta?) -> Bool {
        if case .counted(_, 0)? = delta { return true }
        return false
    }

    /// At most this many cases are spelled out in one reason.
    private static let caseCap = 3

    /// E143: the cases that went and came, for a reader who has to judge them: `case (200, 150) → (200, 195)`, or
    /// `2 cases removed: 1, 2` and `1 case added: 9`. As many that went as came are paired in their order. Nothing when
    /// the lists aren't written out.
    private static func caseReasons(
        base: ArgumentsFacts, head: ArgumentsFacts?, spelled: (String) -> String
    ) -> [String] {
        guard let old = base.cases, let new = head?.cases else {
            return []
        }
        let removed = old.removingOccurrences(of: new)
        let added = new.removingOccurrences(of: old)
        if removed.count == added.count, removed.count <= caseCap {
            return zip(removed, added).map { "case \(spelled($0)) → \(spelled($1))" }
        }
        return [(removed, "removed"), (added, "added")].compactMap { cases, verb in
            guard !cases.isEmpty else {
                return nil
            }
            let more = cases.count > caseCap ? " and \(cases.count - caseCap) more" : ""
            return "\(cases.count) \(cases.count == 1 ? "case" : "cases") \(verb): "
                + cases.prefix(caseCap).map(spelled).joined(separator: ", ") + more
        }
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
