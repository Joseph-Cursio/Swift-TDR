/// A repository's split and the reason for it.
public struct SplitAssignment: Hashable, Sendable {
    /// The split.
    public var split: CorpusSplit
    /// Why.
    public var reason: SplitReason
}
