import TDReviewCore

/// D6: the head Swift files, in no target, that a test file which left the test targets may have moved to.
///
/// One has a lost file's name, was not there with the same text at base, and is not where a lost file was: a file that
/// stays when its target goes is Dropped with it. No target can hold it, and a file below another `Package.swift` is
/// that package's. Nor is it evidence when a test target newly builds the same text, by a link to it (D20). A text
/// counts once, however many paths lead to it. ``MovedFileCheck`` then tells a moved file from another one with its
/// name.
struct FilesOutsideTargets {
    struct File: Hashable {
        var path: String
        var sha: String
        /// The test target it is in, or the lost file was.
        var module: String
    }

    /// Sorted by path.
    private(set) var head: [File] = []
    /// What was at the same paths at base, so that a test already there is no evidence.
    private(set) var base: [File] = []

    /// The other files are looked at only when some of `baseTests`, the base's test files, is not in `headTests`.
    init(baseTests: [File], headTests: [File], package: PackageSwiftFiles) {
        let kept = Set(headTests.map(\.path))
        let lost = baseTests.filter { !kept.contains($0.path) }
        guard !lost.isEmpty else {
            return
        }
        let after = package.files(.head)
        let before = Dictionary(uniqueKeysWithValues: package.files(.base).files.map { ($0.path, $0) })
        let byName = Dictionary(grouping: lost) { Self.name($0.path) }
        let lostPaths = Set(lost.map(\.path))
        let packages = after.files.filter { $0.path.hasSuffix("/Package.swift") }.map { file in
            file.path.dropLast("Package.swift".count)
        }
        // What is no evidence: a text that a test target builds only since the move, or that was outside at base.
        var known = Set(headTests.filter { before[$0.path]?.sha != $0.sha }.map(\.sha))
        known.formUnion(before.values.filter { $0.place.pathClass == .other }.map(\.sha))
        // The files that were there at base first: of two paths to one text, that one tells what is new in it.
        for file in after.files.filter({ before[$0.path] != nil }) + after.files.filter({ before[$0.path] == nil }) {
            let (path, sha, old) = (file.path, file.sha, before[file.path])
            guard let candidates = byName[Self.name(path)], !lostPaths.contains(path), !known.contains(sha),
                  let module = Self.module(of: sha, among: candidates),
                  after.isOutsideEveryTarget(file),
                  !packages.contains(where: path.hasPrefix) else {
                continue
            }
            if let old {
                guard old.place.pathClass == .other else { continue }
                base.append(File(path: path, sha: old.sha, module: module))
            }
            head.append(File(path: path, sha: sha, module: module))
            known.insert(sha)
        }
        head.sort { $0.path < $1.path }
        base.sort { $0.path < $1.path }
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
