import Foundation

/// The note `corpus fetch` leaves in a clone for each pull request whose head ref and commits it has an
/// answer for: which of them the remote said it does not have, one per line (an empty note: the clone has
/// all of them). `corpus screen` reads a commit that is not in the clone as `missing-commit` only when the
/// note lists it: without that, nothing says whether it is gone, was never fetched, or is there and git
/// could not read it. A file in the clone's `.git`, local state like the clone.
struct FetchRecord: Sendable {
    /// The clone's top-level directory.
    let root: String

    private var directory: URL {
        URL(fileURLWithPath: root, isDirectory: true).appendingPathComponent(".git/revid-corpus", isDirectory: true)
    }

    private func file(_ number: Int) -> URL {
        directory.appendingPathComponent("answered-\(number)")
    }

    /// Whether the remote said it does not have `object` (a commit, or ``CorpusGit/remotePullRef(_:)``) when
    /// pull request `number` was fetched.
    func isAbsent(_ object: String, pullRequest number: Int) -> Bool {
        guard let text = try? String(contentsOf: file(number), encoding: .utf8) else {
            return false
        }
        return text.split(separator: "\n").contains { $0 == object }
    }

    /// Notes the fetch of pull request `number`, with the objects the remote does not have. A later fetch
    /// that gets no answer leaves the note: a draw's commits never change, so what it lists stays gone.
    func write(absent: [String], pullRequest number: Int) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let text = absent.sorted().map { $0 + "\n" }.joined()
        try Data(text.utf8).write(to: file(number), options: .atomic)
    }
}
