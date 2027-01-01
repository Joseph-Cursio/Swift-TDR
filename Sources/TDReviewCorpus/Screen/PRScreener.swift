import Foundation
import TDReviewCore
import TDReviewSwiftProfile

/// `corpus screen` for one drawn pull request, offline: the clone at `<clones>/<database_id>` must
/// hold the merge commit (else `missing-commit` when ``FetchRecord`` lists it as one the remote
/// lacks, and `not-fetched` when it does not, or there is no clone); the merge method and pairs come from
/// ``MergeMethodInference``; then ``SwiftStaticScreen`` reads the landed pair, and ``FuzzTargetScan``
/// the landed head's tree (VA-9 (e)). D23 (no `Package.swift` at either side) is `no-manifest`.
/// Messages name the clone `<clone>`, never its absolute path, so the entry does not depend on where
/// the clones live (NFR-1).
public struct PRScreener: Sendable {
    /// Why a pull request has no landed pair to screen.
    private struct Unscreened: Error {
        var status: ScreenStatus
        var detail: String

        init(status: ScreenStatus, detail: String) {
            self.status = status
            self.detail = detail
        }

        /// `what` says which object is not in the clone.
        init(notFetched what: String) {
            self.init(
                status: .notFetched,
                detail: what
                    + ", and no corpus fetch got the answer that the remote does not have it (run corpus fetch)"
            )
        }
    }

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
                id: pullRequest.id, status: .notFetched, detail: "no clone of the repository (run corpus fetch)"
            )
        }
        let pairs: InferredPairs
        do {
            pairs = try landedPairs(pullRequest, root: root)
        } catch let stop as Unscreened {
            return ScreenEntry(id: pullRequest.id, status: stop.status, detail: stop.detail)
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

    /// The pairs of `pullRequest`, read from the clone at `root`; throws ``Unscreened`` when the clone lacks
    /// the merge commit, or the pull ref and nothing says that the remote lacks it too.
    private func landedPairs(_ pullRequest: DrawnPullRequest, root: String) throws -> InferredPairs {
        // A clone git refuses to read (another user's, a damaged one) has no commit as far as git says.
        _ = try git.checked(["rev-parse", "--git-dir"], in: root)
        let number = pullRequest.number
        let record = FetchRecord(root: root)
        let pairs: InferredPairs
        do {
            pairs = try MergeMethodInference(git: git, root: root).infer(pullRequest)
        } catch CorpusError.missingInput(let message) {
            throw record.isAbsent(pullRequest.mergeCommit, pullRequest: number)
                ? Unscreened(status: .missingCommit, detail: message) : Unscreened(notFetched: message)
        }
        // Without the pull ref a rebase reads `unknown` on the first parent, so the landed pair would
        // depend on a failed connection.
        let pullRef = CorpusGit.remotePullRef(number)
        guard git.commitExists(CorpusGit.pullRef(number), in: root)
            || record.isAbsent(pullRef, pullRequest: number) else {
            throw Unscreened(notFetched: "\(pullRef) is not in the clone")
        }
        return pairs
    }

    /// `error`'s message with the clone's path written `<clone>`.
    private func scrubbed(_ error: any Error, root: String) -> String {
        String(describing: error).replacingOccurrences(of: root, with: "<clone>")
    }
}
