import TDReviewCore

/// NO-2, NO-3, E90: the package path a `#fileID`-spelled issue path names.
///
/// A helper that takes `file: StaticString = #file` reports `#fileID` in Swift 6 language mode,
/// `<Module>/<File>.swift`: the module and the file's name, with no directories. Such a path
/// names a test file when the module is the test's own target module and exactly one Swift file
/// of that target has the name. Swift compiles no module that holds two files of one name, so where the
/// layout gives a target two, SwiftPM leaves one of them out (an `exclude:` of a manifest that is not
/// static, D19), and a file known to be compiled is the one meant; without one the name stays as the
/// runner spelled it. Targets go by their own names here, and `#fileID`'s module is the one
/// SwiftPM builds the target as (E119).
public struct FileIDIndex: Hashable, Sendable {
    /// No file is known, so no `#fileID` path is resolved.
    public static let empty = Self(testFiles: [:])

    /// `<Module>/<File>.swift` → the package paths with that module and name.
    private var paths: [String: Set<String>] = [:]
    /// Every test file's package path.
    private var files: Set<String> = []
    /// D20: the names of the files a target reaches by several paths; a runner may report any of them.
    private var linkedNames: LinkedFileNames = .empty

    /// `testFiles` maps each test-target Swift file's package-relative path to its module.
    public init(testFiles: [String: String]) {
        for (path, module) in testFiles {
            let name = path.split(separator: "/").last.map(String.init) ?? path
            paths["\(TestModuleNames.module(ofTarget: module))/\(name)", default: []].insert(path)
        }
        files = Set(testFiles.keys)
    }

    /// The test-target Swift files among a revision's package-relative `paths`, each placed in
    /// its module by `layout` (IN-6, D19).
    public init(paths: [String], layout: SwiftPackageLayout) {
        var testFiles: [String: String] = [:]
        for path in paths where path.hasSuffix(".swift") {
            if let module = layout.testModule(forSwiftFile: path) {
                testFiles[path] = module
            }
        }
        self.init(testFiles: testFiles)
    }

    /// One revision's test files, each under its one name (D20).
    init(package: SwiftPackageSide) {
        self.init(paths: package.namedPaths, layout: package.layout)
        linkedNames = package.linkedNames
    }

    /// The package path `path` names for a test of `module`: the file's name when it goes by another
    /// (D20); `path` itself when it is a test file's package path or not `<module>/<File>.swift`; the one
    /// file of `module` with that name otherwise, or of several the one in `compiled`, and `path` unchanged
    /// when there is none. `compiled` are test files the runner's build is known to hold.
    public func packagePath(_ path: String, module: String, compiled: Set<String> = []) -> String {
        if !linkedNames.isName(path) {
            return linkedNames.name(of: path)
        }
        let named = files(named: path, module: module)
        let known = named.count > 1 ? named.intersection(compiled) : named
        return known.count == 1 ? known.first ?? path : path
    }

    /// Whether `path` is a test file's package path, or names one or more of `module`'s files.
    func isTestFile(_ path: String, module: String) -> Bool {
        files.contains(path) || !files(named: path, module: module).isEmpty
    }

    /// The test files of `module` that `path` can name: those with its name when it is `<module>/<File>.swift`; none
    /// when it is a test file's package path, or anything else.
    func files(named path: String, module: String) -> Set<String> {
        let prefix = TestModuleNames.module(ofTarget: module) + "/"
        guard !files.contains(path), path.hasPrefix(prefix), !path.dropFirst(prefix.count).contains("/") else {
            return []
        }
        return paths[path] ?? []
    }

    /// `location` with its path resolved by ``packagePath(_:module:compiled:)``.
    public func resolved(_ location: IssueLocation, module: String, compiled: Set<String> = []) -> IssueLocation {
        var resolved = location
        resolved.path = packagePath(location.path, module: module, compiled: compiled)
        return resolved
    }
}
