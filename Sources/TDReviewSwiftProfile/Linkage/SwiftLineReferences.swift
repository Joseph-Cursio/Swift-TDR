import TDReviewCore

/// WL-1: the names some code references and its calls that may be of a test (E123), each by line.
struct SwiftLineReferences: Hashable, Sendable {
    var names: [Int: Set<String>] = [:]
    var calls: [Int: Set<SwiftCallSite>] = [:]

    mutating func merge(_ other: Self) {
        names.merge(other.names) { $0.union($1) }
        calls.merge(other.calls) { $0.union($1) }
    }

    /// Leaves out the calls on a type named `names`, or in one.
    mutating func removeCalls(onTypes names: Set<String>) {
        guard !names.isEmpty else { return }
        calls = calls.mapValues { line in
            line.filter { call in
                guard case .type(let path) = call.receiver else { return true }
                return !names.contains(String(path.prefix { $0 != "." }))
            }
        }
    }

    func names(in span: LineSpan) -> Set<String> {
        (span.start...span.end).reduce(into: []) { $0.formUnion(names[$1] ?? []) }
    }

    func calls(in span: LineSpan) -> Set<SwiftCallSite> {
        (span.start...span.end).reduce(into: []) { $0.formUnion(calls[$1] ?? []) }
    }

    /// Whether a call has one of `wanted` for its name.
    func calls(anyOf wanted: Set<String>) -> Bool {
        calls.values.contains { $0.contains { wanted.contains($0.name) } }
    }
}
