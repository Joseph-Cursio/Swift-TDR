import Foundation
import TDReviewCore

/// Where the corpus lives (E107): `--corpus`'s directory, made absolute against the current
/// directory, or else `docs/corpus` of the git repository that holds the current directory.
public enum CorpusLocation {
    /// The committed corpus, relative to the repository root.
    public static let defaultRelativePath = "docs/corpus"

    /// The corpus root for `explicit` (`--corpus`), resolved from `currentDirectory`.
    public static func resolve(explicit: String?, currentDirectory: String) throws -> URL {
        let base = URL(fileURLWithPath: currentDirectory, isDirectory: true)
        if let explicit {
            guard !explicit.isEmpty else {
                throw CorpusError.invalidInput("--corpus needs a directory; the value is empty")
            }
            return URL(fileURLWithPath: explicit, isDirectory: true, relativeTo: base).absoluteURL.standardizedFileURL
        }
        let repository: GitRepository
        do {
            repository = try GitRepository.discover(containing: currentDirectory)
        } catch {
            throw CorpusError.missingInput(
                "no git repository holds \(currentDirectory), so there is no default corpus; pass --corpus"
            )
        }
        return URL(fileURLWithPath: repository.root, isDirectory: true)
            .appendingPathComponent(defaultRelativePath, isDirectory: true)
    }
}
