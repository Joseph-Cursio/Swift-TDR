/// The static case delta of a matched parameterised test (ID-4, D8).
enum StaticCaseDelta {
    /// ID-4, D8: `nil` when neither side is parameterised, or when the `arguments:` text is
    /// the same on both sides (nothing was added or removed). Cases written out on both sides
    /// give added/removed by multiset difference (E138); otherwise the delta is not static: a
    /// difference of two counts would call exchanged cases added. A side with no arguments runs
    /// one case, so becoming parameterised over `[1, 2, 3]` adds 2 cases.
    static func between(base: ArgumentsFacts?, head: ArgumentsFacts?) -> CaseDelta? {
        guard base?.text != head?.text else { return nil }
        if let base, let head {
            guard let baseCases = base.cases, let headCases = head.cases else { return .notStatic }
            return .counted(
                added: headCases.removingOccurrences(of: baseCases).count,
                removed: baseCases.removingOccurrences(of: headCases).count
            )
        }
        guard let count = (base ?? head)?.caseCount else { return .notStatic }
        let (baseCount, headCount) = base == nil ? (1, count) : (count, 1)
        return .counted(added: max(0, headCount - baseCount), removed: max(0, baseCount - headCount))
    }
}
