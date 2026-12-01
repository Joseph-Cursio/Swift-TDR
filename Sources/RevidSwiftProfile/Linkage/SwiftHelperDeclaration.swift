import RevidCore

/// One helper a test version may reach by name (WL-1, E45): a non-test function or property
/// declaration in a test or test-support file. Paths are relative to the package root.
struct SwiftHelperDeclaration: Hashable, Sendable {
    var file: String
    var span: LineSpan
}
