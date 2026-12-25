import RevidCore

/// Both revisions' Swift files (``RevisionSwiftFiles``), each listed only when a check asks.
struct PackageSwiftFiles {
    /// One revision: repository-relative paths' blob SHAs, and the layout that places them.
    struct Side {
        var blobs: [String: String]
        var layout: SwiftPackageLayout
    }

    let repository: GitRepository
    let packagePrefix: String
    let undecodablePaths: Set<String>
    let base: Side
    let head: Side

    /// Every Swift file of the revision.
    func files(_ revision: Revision) -> RevisionSwiftFiles {
        list(side(revision))
    }

    /// Its Swift files that the other revision has not, or has with another text.
    func changedFiles(_ revision: Revision) -> RevisionSwiftFiles {
        var side = side(revision)
        let other = self.side(revision == .base ? .head : .base).blobs
        side.blobs = side.blobs.filter { other[$0.key] != $0.value }
        return list(side)
    }

    private func side(_ revision: Revision) -> Side {
        revision == .base ? base : head
    }

    private func list(_ side: Side) -> RevisionSwiftFiles {
        RevisionSwiftFiles(
            repository: repository, blobs: side.blobs, packagePrefix: packagePrefix, layout: side.layout,
            undecodablePaths: undecodablePaths
        )
    }
}
