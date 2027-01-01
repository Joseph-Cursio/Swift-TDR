import TDReviewCore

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
        try load(PackageSwiftFiles(
            repository: repository, packagePrefix: packagePrefix, undecodablePaths: undecodablePaths,
            base: PackageSwiftFiles.Side(blobs: base, layout: baseLayout),
            head: PackageSwiftFiles.Side(blobs: head, layout: headLayout)
        ))
    }

    /// The same from files that other checks read too.
    static func load(_ package: PackageSwiftFiles) throws -> Self {
        typealias File = FilesOutsideTargets.File
        func files(_ revision: Revision, _ pathClass: PathClass) -> [File] {
            package.files(revision).files.compactMap { file in
                guard file.place.pathClass == pathClass, let module = file.place.module else { return nil }
                return File(path: file.path, sha: file.sha, module: module)
            }
        }
        let (baseFiles, headFiles) = (files(.base, .test), files(.head, .test))
        // D6: as ``SwiftPackageLayout/unbuiltTestModule(forSwiftFile:)`` has it.
        var baseLeftOut = files(.base, .resourceOrSnapshot)
        var headLeftOut = files(.head, .resourceOrSnapshot)
        let unchanged = Set(baseLeftOut.map { [$0.path, $0.sha] }).intersection(headLeftOut.map { [$0.path, $0.sha] })
        baseLeftOut.removeAll { unchanged.contains([$0.path, $0.sha]) }
        headLeftOut.removeAll { unchanged.contains([$0.path, $0.sha]) }
        let moved = FilesOutsideTargets(baseTests: baseFiles, headTests: headFiles, package: package)
        baseLeftOut = (baseLeftOut + moved.base).sorted { $0.path < $1.path }
        headLeftOut = (headLeftOut + moved.head).sorted { $0.path < $1.path }
        let texts = try package.texts.texts(of: (baseFiles + headFiles + baseLeftOut + headLeftOut).map(\.sha))

        var skipped: [String] = []
        func decode(_ files: [File], side: String) -> [SourceFile] {
            files.compactMap { file in
                guard let text = texts[file.sha] else {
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
}
