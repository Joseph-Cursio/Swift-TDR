/// EX-3, SW-9: a test or test-support target whose hybrid cells are HARNESS-INCOMPATIBLE.
public struct GatedTarget: Hashable, Sendable, Codable {
    public var name: String
    /// `target-missing`, `target-declaration`, `root`, `overlay`, `submodule` or
    /// `support-declaration`.
    public var reason: String

    public init(name: String, reason: String) {
        self.name = name
        self.reason = reason
    }
}
