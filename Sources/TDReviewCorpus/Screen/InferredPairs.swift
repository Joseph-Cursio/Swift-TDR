/// A pull request's pairs as ``MergeMethodInference`` reads them from its clone.
public struct InferredPairs: Hashable, Sendable {
    /// How it landed.
    public var method: MergeMethod
    /// The landed pair's base.
    public var landedBase: String
    /// The landed pair's head: the merge commit.
    public var landedHead: String
    /// The pull request's head commit, when its pull ref was fetched and the commit is present.
    public var reviewedHead: String?
    /// The merge base of ``reviewedHead`` and ``landedBase``.
    public var reviewedBase: String?
    /// A note on the inference, such as why the method is unknown.
    public var detail: String?
}
