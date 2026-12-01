/// One located compiler error from a build log (SW-11).
struct BuildError: Hashable, Sendable {
    /// Relative to the package root when under it, else as printed.
    var path: String
    var line: Int
    var column: Int
    var message: String
    /// The `[#Group]` tag, when the message had one.
    var group: String?
    /// Whether ``path`` lies under the package root.
    var isInPackage: Bool
}
