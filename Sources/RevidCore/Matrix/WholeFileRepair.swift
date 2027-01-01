/// E145: files that load-failure repair emptied whole although each of their errors was in a test, since leaving
/// those tests out alone didn't work.
public struct WholeFileRepair: Hashable, Sendable {
    /// Paths relative to the package root, sorted.
    public var files: [String]
    /// Why the target or the workspace did not build without the tests, such as `link error`; `nil` when other code
    /// needs one of the tests.
    public var buildFailure: String?

    public init(files: [String], buildFailure: String? = nil) {
        self.files = files.sorted()
        self.buildFailure = buildFailure
    }
}
