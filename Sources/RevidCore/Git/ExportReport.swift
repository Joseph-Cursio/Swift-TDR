/// What ``GitRepository/export(_:to:)`` could not write exactly (E13).
public struct ExportReport: Hashable, Sendable {
    /// Groups of paths that differ only in case, each sorted; on a case-insensitive file system
    /// the workspace holds one file per group.
    public var caseCollisions: [[String]] = []
    /// Submodules left empty: the checkout has no repository for them, or it lacks the commit.
    public var missingSubmodules: [String] = []
    /// Submodules written from their repositories in the checkout.
    public var writtenSubmodules: [String] = []

    public init() {
        // Nothing was left out yet.
    }
}
