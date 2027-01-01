import Foundation

/// The commit state of a draw directory in the repository that holds the corpus (never in a clone):
/// an evaluation draw's pull-request list and key sheet are committed before its first run (§13.3).
extension CorpusGit {
    /// The paths under `directory` that git shows as modified, staged, deleted, untracked or conflicted,
    /// as `git status --porcelain` spells them; a directory outside any work tree throws `GitError`.
    func uncommittedPaths(in directory: String) throws -> [String] {
        try uncommittedChanges(in: directory).map(\.path)
    }

    /// ``uncommittedPaths(in:)`` with each path's two-letter porcelain status (`" M"`, `"D "`, `"??"`, ...).
    func uncommittedChanges(in directory: String) throws -> [(status: String, path: String)] {
        let arguments = ["-c", "core.quotePath=false", "status", "--porcelain=v1", "--untracked-files=all", "--", "."]
        return try lines(arguments, in: directory).compactMap { line in
            guard line.count > 3, let path = String(line.dropFirst(3)).components(separatedBy: " -> ").last else {
                return nil
            }
            return (status: String(line.prefix(2)), path: path)
        }
    }

    /// Whether `file` in `directory` is tracked.
    func isTracked(_ file: String, in directory: String) -> Bool {
        (try? lines(["ls-files", "--", file], in: directory).isEmpty == false) ?? false
    }
}
