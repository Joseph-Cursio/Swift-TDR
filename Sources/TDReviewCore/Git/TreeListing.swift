/// The files of one committed tree under a directory, as TD-Review reads them (IN-6, D20, D22).
public struct TreeListing: Hashable, Sendable {
    /// Blob SHAs keyed by path relative to the repository root. A symbolic link that resolves
    /// within the tree maps to its target's blob, under the link's own path; a link to a
    /// directory adds every file under that directory, under the link's path (D20).
    public var blobs: [String: String]
    /// For each path of ``blobs`` that leads through a directory link: where the entry is, its path with
    /// every link to a directory followed (a link to a file is an entry of its own). Two paths that name one
    /// entry have the same value; an entry's own path is not a key (D20).
    public var linkedPaths: [String: String]
    /// Symbolic links that could not be resolved within the tree (absolute, outside the tree,
    /// a submodule, missing, or more than 8 hops), relative to the repository root and
    /// sorted. They are left out of ``blobs`` (D20).
    public var unresolvedSymlinks: [String]
    /// Symbolic links to their own directory or an ancestor of it (the repository root
    /// included), relative to the repository root and sorted. Expanding one would list the
    /// files around it again, so it is not followed and adds nothing to ``blobs`` (D20).
    public var enclosingSymlinks: [String]
    /// Paths that are not valid UTF-8, spelled with octal escapes of the invalid bytes (and
    /// `\\` for a backslash), sorted. They are in ``blobs`` under that spelling (D22).
    public var undecodablePaths: [String]
    /// Submodule commits (gitlinks, mode `160000`): the recorded commit SHA keyed by path relative
    /// to the repository root. They are not in ``blobs``; the arm's workspace still holds the
    /// submodule at that commit (E13), so the IN-2 partitions hash these pairs too (E68).
    public var gitlinks: [String: String]

    /// A listing from its parts.
    public init(
        blobs: [String: String],
        linkedPaths: [String: String] = [:],
        unresolvedSymlinks: [String] = [],
        enclosingSymlinks: [String] = [],
        undecodablePaths: [String] = [],
        gitlinks: [String: String] = [:]
    ) {
        self.blobs = blobs
        self.linkedPaths = linkedPaths
        self.unresolvedSymlinks = unresolvedSymlinks
        self.enclosingSymlinks = enclosingSymlinks
        self.undecodablePaths = undecodablePaths
        self.gitlinks = gitlinks
    }
}
