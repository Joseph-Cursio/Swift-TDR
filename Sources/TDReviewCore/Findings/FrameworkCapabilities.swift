/// A framework's result channel and what it reports (§11.2, E40).
public struct FrameworkCapabilities: Hashable, Sendable, Codable, Comparable {
    public var framework: String
    public var flags: CapabilityFlags

    public init(framework: String, flags: CapabilityFlags) {
        self.framework = framework
        self.flags = flags
    }

    /// A channel that reports nothing beyond pass and fail: every dependent rule is disabled.
    public static let lossy = CapabilityFlags(
        reportsSkipped: false, reportsExpectedFailure: false, reportsXPass: false, caseIdentity: false,
        excludeGranularity: .target, assertionSite: false, stackFrames: false, inProcessParallelism: true,
        isolatedRun: false
    )

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.framework < rhs.framework
    }
}
