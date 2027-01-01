/// E125: a file of shared test code or test data that the pull request changes, and how many tests may use it.
/// The headline names it, because a test that passes on both sides reads Held whatever its support now checks.
public struct SupportFileChange: Hashable, Sendable, Codable {
    /// Relative to the package root.
    public var path: String
    /// `path` as the report prints it, by its shortest suffix that no other path of the report shares (RP-3).
    public var name: String
    public var change: ChangedPath.Change
    /// Whether it holds test code (cause `helper` or `imports`), and not only data (cause `resource`).
    public var isCode: Bool
    /// The tests present at both revisions that CL-2 says may use the file.
    public var tests: Int
    /// E146: of its code only the imports changed, as far as these tests are concerned.
    public var isImportsOnly = false

    public init(
        path: String,
        name: String,
        change: ChangedPath.Change,
        isCode: Bool,
        tests: Int,
        isImportsOnly: Bool = false
    ) {
        self.path = path
        self.name = name
        self.change = change
        self.isCode = isCode
        self.tests = tests
        self.isImportsOnly = isImportsOnly
    }

    /// The files behind the rows' `helper`, `imports` and `resource` causes (CL-2): code before data, so that data
    /// files never push a helper past the headline's cap, then most tests first, then by path (NFR-1). `paths` are
    /// those a name is shortened against. Left out: the manifest, which is no test code and would mark every test; a
    /// test's own traits, which nothing shares; and what a moved test merely reaches now, where no support changed
    /// (``SupportReachChange``).
    static func list(rows: [MatrixRow], changedPaths: [ChangedPath], paths: [String]) -> [Self] {
        let changes = Dictionary(changedPaths.map { ($0.path, $0.change) }) { first, _ in first }
        var files: [String: Self] = [:]
        for row in rows where row.baseKey != nil && row.headKey != nil && !row.facts.isSupportReachedByMove {
            let causes = row.facts.supportCauses.filter { [.helper, .imports, .resource].contains($0.kind) }
            for (causePath, ofPath) in Dictionary(grouping: causes, by: \.path) {
                guard let kind = changes[causePath] else { continue }
                var file = files[causePath] ?? Self(
                    path: causePath, name: ShortPath.of(causePath, among: paths), change: kind, isCode: false, tests: 0,
                    isImportsOnly: true
                )
                file.isCode = file.isCode || ofPath.contains { $0.kind != .resource }
                file.isImportsOnly = file.isImportsOnly && ofPath.allSatisfy { $0.kind == .imports }
                file.tests += 1
                files[causePath] = file
            }
        }
        return files.values.sorted { lhs, rhs in
            if lhs.isCode != rhs.isCode { return lhs.isCode }
            return lhs.tests == rhs.tests ? lhs.path < rhs.path : lhs.tests > rhs.tests
        }
    }
}
