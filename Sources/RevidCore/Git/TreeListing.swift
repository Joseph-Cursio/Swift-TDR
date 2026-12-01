/// The files of one committed tree under a directory, as revid reads them (IN-6, D20, D22).
public struct TreeListing: Hashable, Sendable {
    /// Blob SHAs keyed by path relative to the repository root. A symbolic link that resolves
    /// within the tree maps to its target's blob, under the link's own path; a link to a
    /// directory adds every file under that directory, under the link's path (D20).
    public var blobs: [String: String]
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

    /// A listing from its parts.
    public init(
        blobs: [String: String],
        unresolvedSymlinks: [String] = [],
        enclosingSymlinks: [String] = [],
        undecodablePaths: [String] = []
    ) {
        self.blobs = blobs
        self.unresolvedSymlinks = unresolvedSymlinks
        self.enclosingSymlinks = enclosingSymlinks
        self.undecodablePaths = undecodablePaths
    }
}
