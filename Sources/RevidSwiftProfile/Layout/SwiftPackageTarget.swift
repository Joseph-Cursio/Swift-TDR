/// One target of a ``SwiftPackageLayout`` (D19), also spelled `SwiftPackageLayout.Target`.
public struct SwiftPackageTarget: Hashable, Sendable {
    /// The kind of a target (D19, SW-10).
    public enum Kind: String, Hashable, Sendable {
        /// `.target` (or `.systemLibrary`) that is not test-support.
        case regular
        /// `.testTarget`.
        case test
        /// SW-10: a regular target only test targets depend on, directly or through other
        /// test-support targets.
        case testSupport = "test-support"
        /// `.executableTarget`.
        case executable
        /// `.macro`.
        case macro
        /// `.plugin`.
        case plugin
    }

    /// The target's name; its module's can differ (``TestModuleNames``, E119).
    public var name: String
    /// What kind of target it is.
    public var kind: Kind
    /// The target's root directory relative to the package root, without a trailing slash.
    public var root: String
    /// Excluded paths, relative to the package root, without trailing slashes.
    public var excluded: [String]
    /// For a test-support target: the test targets depending on it (D19), sorted.
    public var dependentTestModules: [String]
    /// D19: the paths of the target's `.copy` / `.process` resource rules, relative to the
    /// package root, without trailing slashes, sorted.
    public var resources: [String]

    /// A target from its parts.
    public init(
        name: String,
        kind: Kind,
        root: String,
        excluded: [String],
        dependentTestModules: [String],
        resources: [String] = []
    ) {
        self.name = name
        self.kind = kind
        self.root = root
        self.excluded = excluded
        self.dependentTestModules = dependentTestModules
        self.resources = resources
    }
}
