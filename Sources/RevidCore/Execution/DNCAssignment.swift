/// EX-4: which DNC kind a test of an excluded unit gets.
public enum DNCAssignment {
    /// `nil` when `file` was not excluded; DNC(unit) when a diagnostic of any round falls in
    /// one of `spans` (the test's own declaration and its context: the enclosing type's
    /// header, stored properties, initialisers and setup); otherwise DNC(collateral).
    public static func outcome(
        file: String, spans: [LineSpan], excluded: Set<String>, diagnosticLines: [String: Set<Int>]
    ) -> Outcome? {
        guard excluded.contains(file) else {
            return nil
        }
        let lines = diagnosticLines[file] ?? []
        let hit = lines.contains { line in spans.contains { $0.start <= line && line <= $0.end } }
        return hit ? .dncUnit : .dncCollateral
    }
}
