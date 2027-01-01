/// What the `@Suite` traits of a type and of those around it say about whether its tests run.
struct SuiteSilence {
    /// SW-15, D4: `.disabled(…)` and `.enabled(if:)`.
    var markers: [SilenceMarker]
    /// E141: the markers of the types that keep their tests from ever running.
    var switchedOffBy: [SilenceMarker]
    /// E147: a type may be switched off; the source alone doesn't say.
    var mayBeSwitchedOff = false
}

extension ModuleTypeIndex.Declaration {
    var isCompiledOut: Bool { placement.clauses.contains(where: \.isCompiledOut) }
}

extension ModuleTypeIndex {
    /// D4: the `@Suite` silencing traits of the type and every enclosing type, outermost first.
    func suiteSilence(for path: [String]) -> SuiteSilence {
        let types = prefixes(of: path)
        return SuiteSilence(
            markers: types.flatMap { suiteMarkers[$0] ?? [] }, switchedOffBy: types.flatMap(switchedOffBy),
            mayBeSwitchedOff: types.contains { (declarations[$0] ?? []).contains(where: \.mayBeSwitchedOff) }
        )
    }

    /// E141: a type declared once in each branch of an `#if` is off only when it is in every branch that can be
    /// compiled. One declared outside any `#if` is off when that declaration is.
    private func switchedOffBy(_ path: String) -> [SilenceMarker] {
        let compiled = (declarations[path] ?? []).filter { !$0.isCompiledOut }
        let isOff = compiled.contains { !$0.switchedOffBy.isEmpty && $0.placement.clauses.isEmpty }
            || compiled.allSatisfy { !$0.switchedOffBy.isEmpty }
        return isOff ? compiled.flatMap(\.switchedOffBy) : []
    }
}
