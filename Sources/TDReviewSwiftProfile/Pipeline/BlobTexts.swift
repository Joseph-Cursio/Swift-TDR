import Foundation
import Synchronization
import TDReviewCore

/// The texts of committed blobs (NFR-4), each read from git once, whichever checks ask for it.
final class BlobTexts: Sendable {
    private let repository: GitRepository
    /// `nil` for a blob that is not UTF-8.
    private let known = Mutex<[String: String?]>([:])

    init(_ repository: GitRepository) {
        self.repository = repository
    }

    /// The text of each blob in `shas`, without those that are not UTF-8. The ones not read before take one
    /// `git cat-file --batch` call.
    func texts(of shas: [String]) throws -> [String: String] {
        try known.withLock { known in
            let missing = Set(shas).filter { known[$0] == nil }
            for (sha, data) in try repository.contents(ofBlobs: Array(missing)) {
                known.updateValue(String(bytes: data, encoding: .utf8), forKey: sha)
            }
            return Set(shas).reduce(into: [:]) { texts, sha in texts[sha] = known[sha, default: nil] }
        }
    }
}
