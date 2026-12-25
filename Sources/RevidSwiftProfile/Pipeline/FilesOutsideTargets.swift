import RevidCore

/// D6: the head Swift files, in no target, that a test file which left the test targets may have moved to.
///
/// One has a lost file's name, was not there with the same text at base, and is not where a lost file was: a file that
/// stays when its target goes is Dropped with it. No target can hold it, and a file below another `Package.swift` is
/// that package's. ``MovedFileCheck`` then tells a moved file from another one with its name.
struct FilesOutsideTargets {
    struct File: Hashable {
        var path: String
        var sha: String
        /// The test target the lost file was in.
        var module: String
    }

    /// One revision: each package-relative path's blob SHA, and where the layout places it.
    struct Side {
        var blobs: [String: String]
        var layout: SwiftPackageLayout
    }

    /// Sorted by path.
    private(set) var head: [File] = []
    /// What was at the same paths at base, so that a test already there is no evidence.
    private(set) var base: [File] = []

    /// The revisions are listed only when some of `baseTests`, the base's test files, is not in `headTests`.
    init(
        baseTests: [(path: String, sha: String)],
        headTests: [(path: String, sha: String)],
        sides: () -> (base: Side, head: Side)
    ) {
        let kept = Set(headTests.map(\.path))
        guard baseTests.contains(where: { !kept.contains($0.path) }) else {
            return
        }
        let (before, after) = sides()
        let lost = baseTests.filter { !kept.contains($0.path) }.compactMap { file in
            before.layout.testModule(forSwiftFile: file.path).map { File(path: file.path, sha: file.sha, module: $0) }
        }
        let byName = Dictionary(grouping: lost) { Self.name($0.path) }
        let lostPaths = Set(lost.map(\.path))
        let packages = after.blobs.keys.filter { $0.hasSuffix("/Package.swift") }
            .map { $0.dropLast("Package.swift".count) }
        for (path, sha) in after.blobs.sorted(by: { $0.key < $1.key }) {
            guard let candidates = byName[Self.name(path)], !lostPaths.contains(path), before.blobs[path] != sha,
                  let module = Self.module(of: sha, among: candidates),
                  after.layout.isOutsideEveryTarget(path),
                  !packages.contains(where: path.hasPrefix) else {
                continue
            }
            if let old = before.blobs[path] {
                guard before.layout.classify(path).pathClass == .other else { continue }
                base.append(File(path: path, sha: old, module: module))
            }
            head.append(File(path: path, sha: sha, module: module))
        }
    }

    /// The target the file came from: that of the lost files with its name, or with its text too when they are of
    /// several targets.
    private static func module(of sha: String, among lost: [File]) -> String? {
        let modules = Set(lost.map(\.module))
        return modules.count == 1 ? modules.first : lost.filter { $0.sha == sha }.map(\.module).min()
    }

    private static func name(_ path: String) -> Substring {
        path.split(separator: "/").last ?? ""
    }
}
