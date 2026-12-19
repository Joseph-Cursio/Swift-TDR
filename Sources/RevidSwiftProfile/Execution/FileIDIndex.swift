import RevidCore

/// NO-2, NO-3, E90: the package path a `#fileID`-spelled issue path names.
///
/// A helper that takes `file: StaticString = #file` reports `#fileID` in Swift 6 language mode,
/// `<Module>/<File>.swift`: the module and the file's name, with no directories. Such a path
/// names a test file when the module is the test's own target module and exactly one Swift file
/// of that target has the name; a name two files of the target share stays as the runner spelled
/// it, since either could be meant. Targets go by their own names here, and `#fileID`'s module is the one
/// SwiftPM builds the target as (E119).
public struct FileIDIndex: Hashable, Sendable {
    /// No file is known, so no `#fileID` path is resolved.
    public static let empty = Self(testFiles: [:])

    /// `<Module>/<File>.swift` → the one package path with that module and name.
    private var unique: [String: String] = [:]
    /// Every test file's package path.
    private var files: Set<String> = []

    /// `testFiles` maps each test-target Swift file's package-relative path to its module.
    public init(testFiles: [String: String]) {
        var byFileID: [String: [String]] = [:]
        for (path, module) in testFiles {
            let name = path.split(separator: "/").last.map(String.init) ?? path
            byFileID["\(TestModuleNames.module(ofTarget: module))/\(name)", default: []].append(path)
        }
        unique = byFileID.compactMapValues { $0.count == 1 ? $0.first : nil }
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

    /// The package path `path` names for a test of `module`: `path` itself when it is a test
    /// file's package path or not `<module>/<File>.swift`; the one file of `module` with that
    /// name otherwise, and `path` unchanged when there is none or several.
    public func packagePath(_ path: String, module: String) -> String {
        let prefix = TestModuleNames.module(ofTarget: module) + "/"
        guard !files.contains(path), path.hasPrefix(prefix) else {
            return path
        }
        let name = path.dropFirst(prefix.count)
        guard !name.isEmpty, !name.contains("/") else {
            return path
        }
        return unique[path] ?? path
    }

    /// `location` with its path resolved by ``packagePath(_:module:)``.
    public func resolved(_ location: IssueLocation, module: String) -> IssueLocation {
        var resolved = location
        resolved.path = packagePath(location.path, module: module)
        return resolved
    }
}
