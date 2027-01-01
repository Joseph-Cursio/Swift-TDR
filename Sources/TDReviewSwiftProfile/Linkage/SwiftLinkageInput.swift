import TDReviewCore

/// What ``SwiftLinkage/build(_:)`` reads (CL-7, WL-1): the same repository, commits and package
/// prefix the classification read, and its result.
public struct SwiftLinkageInput: Sendable {
    /// The repository holding both commits.
    public var repository: GitRepository
    /// Full SHA of the base commit (`MatrixRequest.selection.base`).
    public var base: String
    /// Full SHA of the head commit (`MatrixRequest.selection.head`).
    public var head: String
    /// The package directory relative to the repository root; `""` for the root.
    public var packagePrefix: String
    /// ``SwiftClassification/analyze(repository:base:head:packagePrefix:)``'s result for the same
    /// commits and prefix: the rows, the changed paths and each side's inventory, test sources
    /// and layout.
    public var analysis: SwiftRevisionAnalysis

    /// An input from its parts.
    public init(
        repository: GitRepository,
        base: String,
        head: String,
        packagePrefix: String,
        analysis: SwiftRevisionAnalysis
    ) {
        self.repository = repository
        self.base = base
        self.head = head
        self.packagePrefix = packagePrefix
        self.analysis = analysis
    }
}
