/// The matching steps of `docs/metrics-provider-contract.md`, small enough to check the document's example and its hard
/// cases. It is not TD-Review's implementation, which is M2's (TK-5).
struct MetricsProviderMatching {
    /// `<step>: <base symbol> → <head symbol> <scores>`, in head order within each step.
    private(set) var deltas: [String] = []
    private(set) var removed: [MetricsProviderFunction]
    private(set) var new: [MetricsProviderFunction]
    /// Removed and new functions that had several candidates in some step: ID-5's "possible split" link.
    private(set) var linked: Set<MetricsProviderFunction> = []

    init(
        base: [MetricsProviderFunction],
        head: [MetricsProviderFunction],
        body: (MetricsProviderFunction, String) throws -> [String]
    ) rethrows {
        removed = base
        new = head
        let positional = Set((base + head).filter(\.positionalKey).map(\.key))
        try match("key") { function, _ in positional.contains(function.key) ? nil : [function.key] }
        try match("body") { function, side in try [function.kind] + body(function, side) }
        try match("symbol") { function, _ in [function.module, function.symbol, function.file] }
        try match("symbol") { function, _ in [function.module, function.symbol] }
        linked.formIntersection(removed + new)
    }

    /// Pairs the functions for which `value` is the same and held by one function on each side.
    private mutating func match(
        _ step: String, _ value: (MetricsProviderFunction, String) throws -> [String]?
    ) rethrows {
        for candidate in new {
            guard let wanted = try value(candidate, "head") else { continue }
            let olds = try removed.filter { try value($0, "base") == wanted }
            let news = try new.filter { try value($0, "head") == wanted }
            guard let old = olds.first else { continue }
            guard olds.count == 1, news.count == 1 else {
                linked.formUnion(olds + news)
                continue
            }
            removed.removeAll { $0 == old }
            new.removeAll { $0 == candidate }
            let scores = "\(old.cyclomatic)→\(candidate.cyclomatic) \(old.cognitive)→\(candidate.cognitive)"
            deltas.append("\(step): \(old.symbol) → \(candidate.symbol) \(scores)")
        }
    }
}
