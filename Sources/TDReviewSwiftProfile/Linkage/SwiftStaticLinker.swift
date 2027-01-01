import TDReviewCore

/// WL-1's `[static]` join (E45): a test version's referenced names against the hunks' changed
/// symbols on the same side.
enum SwiftStaticLinker {
    /// E45: the versions whose links a row unions: both for unchanged, support-affected,
    /// modified-* and expectation-rerecorded rows; the head version for new rows; the base
    /// version for dropped and silenced rows.
    static func sides(of changeClass: ChangeClass) -> [Revision] {
        switch changeClass {
        case .new:
            [.head]

        case .dropped, .silenced:
            [.base]

        case .unchanged, .supportAffected, .modifiedStructural, .modifiedAssertive, .modifiedInput,
             .expectationRerecorded:
            [.base, .head]
        }
    }

    /// The hunks one version links, each with the names of its matched symbols.
    ///
    /// A hunk is linked when a name in `names` equals the `name` of one of its symbols on
    /// `side`, and:
    /// - its module is in `reach` (the production modules of the test's target on that side);
    ///   a `nil` reach (convention fallback) or a hunk with no module is not filtered;
    /// - for an operator or subscript symbol, `names` also holds its container; one with no container
    ///   (a global operator function) never links by name.
    static func matches(
        names: Set<String>,
        hunks: [ProductionHunk],
        side: Revision,
        reach: [String]?
    ) -> [HunkID: Set<String>] {
        var matches: [HunkID: Set<String>] = [:]
        for hunk in hunks {
            if let reach, let module = hunk.module, !reach.contains(module) {
                continue
            }
            let matched = hunk.symbols(side).filter { symbol in
                guard names.contains(symbol.name) else { return false }
                // Operators and subscripts are named alike everywhere: they link only with their container.
                guard symbol.kind == "operator" || symbol.kind == "subscript" else { return true }
                return symbol.container.map(names.contains) ?? false
            }
            if !matched.isEmpty {
                matches[hunk.id] = Set(matched.map(\.name))
            }
        }
        return matches
    }

    /// E45: a row's `[static]` links, the union of its versions' matches; each link records the
    /// sides whose version made it and every matched name. Sorted by hunk.
    static func links(base: [HunkID: Set<String>], head: [HunkID: Set<String>]) -> [HunkLink] {
        Set(base.keys).union(head.keys).sorted().map { hunk in
            let sides: [Revision] = [base[hunk].map { _ in .base }, head[hunk].map { _ in .head }].compactMap(\.self)
            let symbols = (base[hunk] ?? []).union(head[hunk] ?? [])
            return HunkLink(hunk: hunk, via: .static, sides: sides, symbols: Array(symbols))
        }
    }
}
