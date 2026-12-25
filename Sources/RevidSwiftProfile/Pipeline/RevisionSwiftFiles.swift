import Foundation
import RevidCore

/// One revision's committed Swift files, read from their blobs only when a check asks for them (NFR-4): what
/// classification needs from outside the test targets, such as whether a function a test no longer calls is still
/// declared (D12). ``SwiftTestSources`` holds the test targets' own files.
///
/// Reading every production file of a large package would cost more than the rest of classification, so ask only
/// when a row depends on the answer, and for as few files as the layout allows.
struct RevisionSwiftFiles: Sendable {
    /// One Swift file: its path relative to the package root, its blob and where the layout places it (IN-6).
    struct File: Hashable, Sendable {
        var path: String
        var sha: String
        var place: SwiftPathClassification
    }

    /// Every Swift file of the package at the revision, sorted by path (NFR-1), without those whose path is not
    /// UTF-8 (D22).
    let files: [File]
    private let repository: GitRepository
    private let layout: SwiftPackageLayout

    /// `blobs` maps repository-relative paths to blob SHAs (``GitRepository/tree(at:under:)``), as `undecodablePaths`
    /// spells its own.
    init(
        repository: GitRepository,
        blobs: [String: String],
        packagePrefix: String,
        layout: SwiftPackageLayout,
        undecodablePaths: Set<String> = []
    ) {
        self.repository = repository
        self.layout = layout
        files = blobs.compactMap { repoPath, sha -> File? in
            guard repoPath.hasSuffix(".swift"), !undecodablePaths.contains(repoPath),
                  let path = ChangedPathDiff.packageRelativePath(repoPath, prefix: packagePrefix) else {
                return nil
            }
            return File(path: path, sha: sha, place: layout.classify(path))
        }
        .sorted { $0.path < $1.path }
    }

    /// The module of the target that builds `file` (E119); `nil` when none does.
    func module(of file: File) -> String? {
        layout.target(building: file.path).map(TestModuleNames.module(ofTarget:))
    }

    /// The contents of the files that `isIncluded` picks, in path order, read with one `git cat-file --batch` call. One
    /// that is not UTF-8 is left out.
    func sources(where isIncluded: (File) -> Bool) throws -> [SourceFile] {
        let picked = files.filter(isIncluded)
        guard !picked.isEmpty else {
            return []
        }
        let texts = try texts(of: picked)
        return picked.compactMap { file in texts[file.sha].map { SourceFile(path: file.path, contents: $0) } }
    }

    /// The contents of `files`, of either revision, by blob, read with one `git cat-file --batch` call. One that is
    /// not UTF-8 is left out.
    func texts(of files: [File]) throws -> [String: String] {
        try repository.contents(ofBlobs: files.map(\.sha)).compactMapValues { String(bytes: $0, encoding: .utf8) }
    }
}
