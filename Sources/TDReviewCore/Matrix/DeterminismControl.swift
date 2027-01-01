/// A control pinned in every arm, with what it may hide (EX-11, §12.6).
public struct DeterminismControl: Hashable, Sendable, Codable {
    public var name: String
    /// What the control sets, e.g. `SWIFT_DETERMINISTIC_HASHING=1`.
    public var setting: String
    /// What a reader should know the control can mask.
    public var mayMask: String

    public init(name: String, setting: String, mayMask: String) {
        self.name = name
        self.setting = setting
        self.mayMask = mayMask
    }
}
