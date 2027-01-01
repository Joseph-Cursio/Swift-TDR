import TDReviewCore

/// One declaration a test version may reach (WL-1), by file and lines: a helper, by its name (E45: a non-test function
/// or property declaration in a test or test-support file), or a test, by a call of it (E123). Paths are relative to
/// the package root.
struct SwiftHelperDeclaration: Hashable, Sendable {
    var file: String
    var span: LineSpan
    /// E123: reached by a call, which doesn't evaluate its attributes.
    var isCalled = false
}
