/// IN-6 "(profile + CF-1)": what the configuration adds to the profile's path classes (E59).
public struct ClassificationDeclarations: Hashable, Sendable {
    /// Target names declared test support (SW-10's override, OQ-2).
    public var testSupport: [String]
    /// Snapshot globs: a matching path that is not Swift source, outside every test and
    /// test-support target, is `resource/snapshot`.
    public var snapshots: [GlobPattern]

    public init(testSupport: [String] = [], snapshots: [GlobPattern] = []) {
        self.testSupport = testSupport
        self.snapshots = snapshots
    }

    /// Nothing declared.
    public static let empty = Self()

    /// Whether `path` is a declared snapshot: it matches a glob and is not a `.swift` file
    /// (a snapshot is data; Swift sources keep the profile's class).
    public func isSnapshot(_ path: String) -> Bool {
        !path.hasSuffix(".swift") && snapshots.contains { $0.matches(path) }
    }
}
