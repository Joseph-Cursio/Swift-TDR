/// E148: where a literal of a test's body stands, as far as it decides whether replacing it replaces an input.
public enum LiteralPlace: Hashable, Sendable {
    case code
    /// In the condition of an `if`, `guard`, `while` or `where`; not the value that an `if let` binds.
    case condition
    /// After `??`: what the test takes when the code gives nothing.
    case fallback
    /// A bound of a range that a loop goes through, which may only count attempts.
    case loop
    /// The code under test never gets it, such as what a `print` is told.
    case unused
}
