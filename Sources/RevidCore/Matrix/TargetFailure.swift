/// EX-4: a test target that repair could not bring to load: its tests are DNC(target).
public struct TargetFailure: Hashable, Sendable, Codable {
    public var target: String
    /// "link error", "no location" or "round limit (N)".
    public var reason: String

    public init(target: String, reason: String) {
        self.target = target
        self.reason = reason
    }
}
