/// One path that differs between base and head, with its IN-6 class.
public struct ChangedPath: Hashable, Sendable, Codable, Comparable {
    public enum Change: String, CaseIterable, Hashable, Sendable, Codable {
        case added, deleted, modified
    }

    /// Relative to the package root.
    public var path: String
    public var change: Change
    public var pathClass: PathClass
    /// The target module the path belongs to, when the profile knows it
    /// (for `test`, `test-support` and `resource/snapshot` paths under a test target).
    public var module: String?
    /// For a `test-support` path (SW-10, D19): every test target that depends on its target,
    /// directly or through other test-support targets. Sorted. Empty otherwise.
    public var dependentTestModules: [String]

    public init(
        path: String,
        change: Change,
        pathClass: PathClass,
        module: String?,
        dependentTestModules: [String] = []
    ) {
        self.path = path
        self.change = change
        self.pathClass = pathClass
        self.module = module
        self.dependentTestModules = dependentTestModules
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.path < rhs.path
    }
}
