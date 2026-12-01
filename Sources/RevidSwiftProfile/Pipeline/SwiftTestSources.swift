import Foundation
import RevidCore

/// The test-target Swift sources of both revisions, read from committed blobs (NFR-4).
public struct SwiftTestSources: Hashable, Sendable {
    /// Swift files in a test target at base, paths relative to the package root, sorted by path.
    public var base: [SourceFile]
    /// Swift files in a test target at head, paths relative to the package root, sorted by path.
    public var head: [SourceFile]
    /// One line per file that is not valid UTF-8 and was left out: base first, then head, by path.
    public var warnings: [String]

    /// Sources and warnings as read.
    public init(base: [SourceFile], head: [SourceFile], warnings: [String]) {
        self.base = base
        self.head = head
        self.warnings = warnings
    }

    /// Reads every Swift file that each side's layout places in a test target (D19), on both
    /// sides, with one `git cat-file --batch` call. With the default convention layouts that
    /// is `Tests/<Target>/**.swift`.
    ///
    /// `base` and `head` map repository-relative paths to blob SHAs
    /// (``GitRepository/blobs(at:under:)``). Paths in `undecodablePaths` (repository-relative,
    /// D22) are never read. A file that does not decode as UTF-8 becomes a warning and is skipped.
    public static func load(
        from repository: GitRepository,
        base: [String: String],
        head: [String: String],
        packagePrefix: String,
        baseLayout: SwiftPackageLayout = .conventional,
        headLayout: SwiftPackageLayout = .conventional,
        undecodablePaths: Set<String> = []
    ) throws -> Self {
        let baseFiles = testBlobs(in: base, prefix: packagePrefix, layout: baseLayout, skipping: undecodablePaths)
        let headFiles = testBlobs(in: head, prefix: packagePrefix, layout: headLayout, skipping: undecodablePaths)
        let contents = try repository.contents(ofBlobs: (baseFiles + headFiles).map(\.sha))

        var skipped: [String] = []
        func decode(_ files: [(path: String, sha: String)], side: String) -> [SourceFile] {
            files.compactMap { file in
                guard let data = contents[file.sha], let text = String(bytes: data, encoding: .utf8) else {
                    skipped.append("skipped \(file.path) at \(side): not valid UTF-8, so its tests are not inventoried")
                    return nil
                }
                return SourceFile(path: file.path, contents: text)
            }
        }
        let baseSources = decode(baseFiles, side: "base")
        let headSources = decode(headFiles, side: "head")
        return Self(base: baseSources, head: headSources, warnings: skipped)
    }

    /// Package-relative paths and SHAs of the test-target Swift files in a blob map, sorted by path.
    private static func testBlobs(
        in blobs: [String: String],
        prefix packagePrefix: String,
        layout: SwiftPackageLayout,
        skipping undecodable: Set<String>
    ) -> [(path: String, sha: String)] {
        blobs.compactMap { repoPath, sha -> (path: String, sha: String)? in
            guard !undecodable.contains(repoPath),
                  let path = ChangedPathDiff.packageRelativePath(repoPath, prefix: packagePrefix),
                  layout.testModule(forSwiftFile: path) != nil else {
                return nil
            }
            return (path: path, sha: sha)
        }
        .sorted { $0.path < $1.path }
    }
}
