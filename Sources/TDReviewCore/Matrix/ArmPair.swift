/// FI-10: an old-code cell and the new-code cell it is compared with.
public struct ArmPair: Hashable, Sendable, Codable {
    public var old: Arm
    public var new: Arm

    public init(old: Arm, new: Arm) {
        self.old = old
        self.new = new
    }
}
