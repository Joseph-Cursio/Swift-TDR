/// CR1 (EX-9, E101): crashed test processes of one run whose running tests were all rerun alone or
/// given an outcome in a smaller group, none crashing alone.
public struct UnreproducedCrash: Hashable, Sendable, Codable {
    /// EX-6: the hybrid whose selection a pure arm reran; nil for the arm's own run.
    public var rerunFor: Arm?
    public var processes: Int
    /// The tests running in those processes, sorted and unique: tests that share a key are several (E119).
    public var suspects: [PlacedTest]
    /// The suspects rerun alone, sorted.
    public var rerunAlone: [PlacedTest]

    public init(processes: Int, suspects: [PlacedTest], rerunAlone: [PlacedTest], rerunFor: Arm? = nil) {
        self.rerunFor = rerunFor
        self.processes = processes
        self.suspects = Array(Set(suspects)).sorted()
        self.rerunAlone = Array(Set(rerunAlone)).sorted()
    }

    /// The same record, for the pure arm's run of `hybrid`'s selection (EX-6).
    public func rerun(for hybrid: Arm) -> Self {
        var record = self
        record.rerunFor = hybrid
        return record
    }

    /// One record per `rerunFor`: processes summed, tests unioned and sorted; own run first, then by `rerunFor`.
    public static func merged(_ records: [Self]) -> [Self] {
        let groups = Dictionary(grouping: records) { $0.rerunFor }
        let order = groups.keys.sorted { lhs, rhs in
            switch (lhs, rhs) {
            case (nil, _): rhs != nil
            case (_, nil): false
            case let (left?, right?): left < right
            }
        }
        return order.compactMap { rerunFor in
            guard let group = groups[rerunFor] else {
                return nil
            }
            return Self(
                processes: group.reduce(0) { $0 + $1.processes },
                suspects: group.flatMap(\.suspects),
                rerunAlone: group.flatMap(\.rerunAlone),
                rerunFor: rerunFor
            )
        }
    }
}
