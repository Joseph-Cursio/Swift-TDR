import TDReviewCore

/// The IN-6 class of one package path under a ``SwiftPackageLayout`` (D19).
public struct SwiftPathClassification: Hashable, Sendable {
    /// The path's class.
    public var pathClass: PathClass
    /// The target module, for `test`, `test-support` and `resource/snapshot` paths.
    public var module: String?
    /// For a `test-support` path (SW-10): the test targets depending on its target, directly
    /// or through other test-support targets, sorted. Empty otherwise.
    public var dependentTestModules: [String]

    /// A classification from its parts.
    public init(pathClass: PathClass, module: String? = nil, dependentTestModules: [String] = []) {
        self.pathClass = pathClass
        self.module = module
        self.dependentTestModules = dependentTestModules
    }
}
