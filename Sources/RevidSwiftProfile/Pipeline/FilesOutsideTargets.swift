import RevidCore

/// D6: the head Swift files, in no target, that a test file which left the test targets may have moved to.
///
/// One has a lost file's name, was not there with the same text at base, and is not where a lost file was: a file that
/// stays when its target goes is Dropped with it. No target can hold it, and a file below another `Package.swift` is
/// that package's. Nor has it left when its target still builds it by a link (D20). ``MovedFileCheck`` then tells a
/// moved file from another one with its name.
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
        let built = Set(headTests.map { File(path: String(Self.name($0.path)), sha: $0.sha, module: $0.module) })
        for file in after.files {
            let (path, sha, old) = (file.path, file.sha, before[file.path])
            guard let candidates = byName[Self.name(path)], !lostPaths.contains(path), old?.sha != sha,
                  let module = Self.module(of: sha, among: candidates),
                  !built.contains(File(path: String(Self.name(path)), sha: sha, module: module)),
                  after.isOutsideEveryTarget(file),
                  !packages.contains(where: path.hasPrefix) else {
                continue
            }
            if let old {
                guard old.place.pathClass == .other else { continue }
                base.append(File(path: path, sha: old.sha, module: module))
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
