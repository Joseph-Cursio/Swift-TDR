import Foundation
import RevidCore
import RevidSwiftProfile

/// `corpus screen` for one drawn pull request, offline: the clone at `<clones>/<database_id>` must
/// hold the merge commit (else `missing-commit`); the merge method and pairs come from
/// ``MergeMethodInference``; then ``SwiftStaticScreen`` reads the landed pair, and ``FuzzTargetScan``
/// the landed head's tree (VA-9 (e)). D23 (no `Package.swift` at either side) is `no-manifest`.
/// Messages name the clone `<clone>`, never its absolute path, so the entry does not depend on where
/// the clones live (NFR-1).
public struct PRScreener: Sendable {
    let git: CorpusGit
    /// The clones directory.
    let clones: URL

    /// A screener of the clones under `clones`.
    public init(clones: URL, git: CorpusGit = CorpusGit()) {
        self.git = git
        self.clones = clones
    }

    /// The clone of the repository `databaseId`.
    func clone(_ databaseId: Int) -> String {
        clones.appendingPathComponent(String(databaseId), isDirectory: true).path
    }

    /// The screen entry of `pullRequest`.
    public func screen(_ pullRequest: DrawnPullRequest) -> ScreenEntry {
        let root = clone(pullRequest.databaseId)
        guard FileManager.default.fileExists(atPath: root + "/.git") else {
            return ScreenEntry(
                id: pullRequest.id, status: .missingCommit, detail: "no clone of the repository (run corpus fetch)"
            )
        }
        let pairs: InferredPairs
        do {
            pairs = try MergeMethodInference(git: git, root: root).infer(pullRequest)
        } catch CorpusError.missingInput(let message) {
            return ScreenEntry(id: pullRequest.id, status: .missingCommit, detail: message)
        } catch {
            return ScreenEntry(id: pullRequest.id, status: .error, detail: scrubbed(error, root: root))
        }
        var entry = ScreenEntry(
            id: pullRequest.id,
            status: .screened,
            detail: pairs.detail,
            mergeMethod: pairs.method,
            landedBase: pairs.landedBase,
            landedHead: pairs.landedHead,
            reviewedHead: pairs.reviewedHead,
            reviewedBase: pairs.reviewedBase
        )
        do {
            let result = try SwiftStaticScreen.screen(
                repository: GitRepository(root: root), base: pairs.landedBase, head: pairs.landedHead
            )
            var fields = ScreenFields(result)
            fields.fuzzTargetFilesHead = try FuzzTargetScan(git: git, root: root).files(at: pairs.landedHead)
            entry.screen = fields
        } catch let error as MissingManifestError {
            entry.status = .noManifest
            entry.detail = error.description
        } catch {
            entry.status = .error
            entry.detail = scrubbed(error, root: root)
        }
        return entry
    }

    /// `error`'s message with the clone's path written `<clone>`.
    private func scrubbed(_ error: any Error, root: String) -> String {
        String(describing: error).replacingOccurrences(of: root, with: "<clone>")
    }
}
