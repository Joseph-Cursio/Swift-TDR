/// The static case delta of a matched parameterised test (ID-4, D8).
enum StaticCaseDelta {
    /// ID-4, D8: `nil` when neither side is parameterised, or when the `arguments:` text is
    /// the same on both sides (nothing was added or removed). Element lists on both sides
    /// give added/removed by multiset difference; otherwise static counts on both sides
    /// give the count difference; otherwise the delta is not static. A side with no
    /// arguments runs one case, so becoming parameterised over `[1, 2, 3]` adds 2 cases.
    static func between(base: ArgumentsFacts?, head: ArgumentsFacts?) -> CaseDelta? {
        guard base != nil || head != nil, base?.text != head?.text else { return nil }
        let baseFacts = base ?? singleCase
        let headFacts = head ?? singleCase
        if let baseValues = baseFacts.caseValues, let headValues = headFacts.caseValues {
            return .counted(
                added: headValues.removingOccurrences(of: baseValues).count,
                removed: baseValues.removingOccurrences(of: headValues).count
            )
        }
        if let baseCount = baseFacts.caseCount, let headCount = headFacts.caseCount {
            return .counted(added: max(0, headCount - baseCount), removed: max(0, baseCount - headCount))
        }
        return .notStatic
    }

    /// ID-4: a test without `arguments:` is one static case, with no element list.
    private static let singleCase = ArgumentsFacts(text: "", caseCount: 1, caseValues: nil)
}
