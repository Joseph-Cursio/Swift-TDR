import Synchronization
import TDReviewCore

/// Both revisions' files, for every check of a classification that reads them: the inventory (``SwiftTestSources``),
/// what is around a moved test (D9), renamed helpers (D12) and superclasses of other targets (D21). Each revision is
/// listed once and each text read once.
final class PackageSwiftFiles: Sendable {
    /// One revision: repository-relative paths' blob SHAs, and the layout that places them.
    struct Side: Sendable {
        /// Without the other paths of a file that a target reaches by several (D20, ``LinkedFilePair/sourceBlobs()``),
        /// so that no declaration is read twice.
        var blobs: [String: String]
        var layout: SwiftPackageLayout
        /// Every path, since a test can read a resource by any.
        var everyBlob: [String: String]

        /// `everyBlob` is `blobs` when no file has another path.
        init(blobs: [String: String], layout: SwiftPackageLayout, everyBlob: [String: String]? = nil) {
            self.blobs = blobs
            self.layout = layout
            self.everyBlob = everyBlob ?? blobs
        }
    }

    let base: Side
    let head: Side
    private let packagePrefix: String
    private let undecodablePaths: Set<String>
    let texts: BlobTexts
    private let listed = Mutex<[Revision: RevisionSwiftFiles]>([:])

    /// `undecodablePaths` are repository-relative (D22).
    init(repository: GitRepository, packagePrefix: String, undecodablePaths: Set<String>, base: Side, head: Side) {
        self.packagePrefix = packagePrefix
        self.undecodablePaths = undecodablePaths
        self.base = base
        self.head = head
        texts = BlobTexts(repository)
    }

    /// Two revisions with each linked file under its one name (D20).
    convenience init(repository: GitRepository, linked: LinkedFilePair, undecodablePaths: Set<String>) {
        let blobs = linked.sourceBlobs()
        self.init(
            repository: repository, packagePrefix: linked.head.packagePrefix, undecodablePaths: undecodablePaths,
            base: Side(blobs: blobs.base, layout: linked.base.layout, everyBlob: linked.base.tree.blobs),
            head: Side(blobs: blobs.head, layout: linked.head.layout, everyBlob: linked.head.tree.blobs)
        )
    }

    /// Every Swift file of the revision.
    func files(_ revision: Revision) -> RevisionSwiftFiles {
        listed.withLock { listed in
            if let files = listed[revision] { return files }
            let side = side(revision)
            let files = RevisionSwiftFiles(
                texts: texts, blobs: side.blobs, packagePrefix: packagePrefix, layout: side.layout,
                undecodablePaths: undecodablePaths
            )
            listed[revision] = files
            return files
        }
    }

    /// Its Swift files that the other revision has not, or has with another text.
    func changedFiles(_ revision: Revision) -> RevisionSwiftFiles {
        let other = files(revision == .base ? .head : .base).blobs
        return files(revision).filter { other[$0.path] != $0.sha }
    }

    /// The resources and snapshots of the targets in `modules`, and what those exclude, by every path.
    func resources(of modules: Set<String>, at revision: Revision) -> [RevisionSwiftFiles.File] {
        let side = side(revision)
        return side.everyBlob.compactMap { repoPath, sha -> RevisionSwiftFiles.File? in
            guard !undecodablePaths.contains(repoPath),
                  let path = ChangedPathDiff.packageRelativePath(repoPath, prefix: packagePrefix) else {
                return nil
            }
            let place = side.layout.classify(path)
            guard place.pathClass == .resourceOrSnapshot, place.module.map(modules.contains) == true else {
                return nil
            }
            return RevisionSwiftFiles.File(path: path, sha: sha, place: place)
        }
        .sorted { $0.path < $1.path }
    }

    private func side(_ revision: Revision) -> Side {
        revision == .base ? base : head
    }
}
