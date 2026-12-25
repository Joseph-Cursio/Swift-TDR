import Foundation
import RevidCore

/// The test-target Swift sources of both revisions, read from committed blobs (NFR-4).
public struct SwiftTestSources: Hashable, Sendable {
    /// Swift files in a test target at base, paths relative to the package root, sorted by path.
    public var base: [SourceFile]
    /// Swift files in a test target at head, paths relative to the package root, sorted by path.
    public var head: [SourceFile]
    /// D6: Swift files that belong to a test target by their place but that it does not build
    /// (``SwiftPackageLayout/unbuiltTestModule(forSwiftFile:)``), at base and at head, sorted by path.
    /// Never inventoried (D19). A file left out at both with the same text is not listed: it is no evidence.
    public var unbuiltBase: [SourceFile] = []
    public var unbuiltHead: [SourceFile] = []
    /// D6: the test target each of those files that is in no target came from (``FilesOutsideTargets``).
    var formerModules: [String: String] = [:]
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
        func files(_ blobs: [String: String], module: (String) -> String?) -> [(path: String, sha: String)] {
            testBlobs(in: blobs, prefix: packagePrefix, module: module, skipping: undecodablePaths)
        }
        let baseFiles = files(base, module: baseLayout.testModule(forSwiftFile:))
        let headFiles = files(head, module: headLayout.testModule(forSwiftFile:))
        var baseLeftOut = files(base, module: baseLayout.unbuiltTestModule(forSwiftFile:))
        var headLeftOut = files(head, module: headLayout.unbuiltTestModule(forSwiftFile:))
        let unchanged = Set(baseLeftOut.map { [$0.path, $0.sha] }).intersection(headLeftOut.map { [$0.path, $0.sha] })
        baseLeftOut.removeAll { unchanged.contains([$0.path, $0.sha]) }
        headLeftOut.removeAll { unchanged.contains([$0.path, $0.sha]) }
        func side(_ blobs: [String: String], _ layout: SwiftPackageLayout) -> FilesOutsideTargets.Side {
            let all = files(blobs) { $0 }
            return .init(blobs: Dictionary(uniqueKeysWithValues: all.map { ($0.path, $0.sha) }), layout: layout)
        }
        let moved = FilesOutsideTargets(baseTests: baseFiles, headTests: headFiles) {
            (side(base, baseLayout), side(head, headLayout))
        }
        baseLeftOut = (baseLeftOut + moved.base.map { ($0.path, $0.sha) }).sorted { $0.path < $1.path }
        headLeftOut = (headLeftOut + moved.head.map { ($0.path, $0.sha) }).sorted { $0.path < $1.path }
        let contents = try repository.contents(
            ofBlobs: (baseFiles + headFiles + baseLeftOut + headLeftOut).map(\.sha)
        )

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
        var sources = Self(base: baseSources, head: headSources, warnings: skipped)
        // One that is not UTF-8 gets no warning: it was not to be inventoried.
        sources.unbuiltBase = decode(baseLeftOut, side: "base")
        sources.unbuiltHead = decode(headLeftOut, side: "head")
        sources.formerModules = Dictionary(uniqueKeysWithValues: moved.head.map { ($0.path, $0.module) })
        return sources
    }

    /// Package-relative paths and SHAs of the files in a blob map that `module` places, sorted by path.
    private static func testBlobs(
        in blobs: [String: String],
        prefix packagePrefix: String,
        module: (String) -> String?,
        skipping undecodable: Set<String>
    ) -> [(path: String, sha: String)] {
        blobs.compactMap { repoPath, sha -> (path: String, sha: String)? in
            guard !undecodable.contains(repoPath),
                  let path = ChangedPathDiff.packageRelativePath(repoPath, prefix: packagePrefix),
                  module(path) != nil else {
                return nil
            }
            return (path: path, sha: sha)
        }
        .sorted { $0.path < $1.path }
    }
}
