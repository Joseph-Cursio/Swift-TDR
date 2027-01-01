/// What the `@Suite` traits of a type and of those around it say about whether its tests run.
struct SuiteSilence {
    /// SW-15, D4: `.disabled(…)` and `.enabled(if:)`.
    var markers: [SilenceMarker]
    /// E141: one of the types keeps its tests from ever running.
    var isSwitchedOff: Bool
}

extension ModuleTypeIndex {
    /// D4: the `@Suite` silencing traits of the type and every enclosing type, outermost first.
    func suiteSilence(for path: [String]) -> SuiteSilence {
        let types = prefixes(of: path)
        return SuiteSilence(
            markers: types.flatMap { suiteMarkers[$0] ?? [] }, isSwitchedOff: types.contains(where: isSwitchedOff)
        )
    }

    /// E141: a type declared once in each branch of an `#if` is off only when it is in every branch that can be
    /// compiled. One declared outside any `#if` is off when that declaration is.
    private func isSwitchedOff(_ path: String) -> Bool {
        let compiled = (declarations[path] ?? []).filter { !$0.isCompiledOut }
        return compiled.contains { $0.isSwitchedOff && $0.placement.clauses.isEmpty }
            || (!compiled.isEmpty && compiled.allSatisfy(\.isSwitchedOff))
    }
}
