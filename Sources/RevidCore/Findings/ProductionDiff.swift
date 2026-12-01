/// E47: whether the PR changes production code, read from IN-6's changed paths.
public struct ProductionDiff: Hashable, Sendable, Codable {
    /// Every changed path is test, test-support, resource/snapshot or provider config (C3).
    /// Manifest and unclassified paths count as possible production changes.
    public var testOnly: Bool
    /// No test, test-support or resource/snapshot path changed.
    public var productionOnly: Bool

    public init(_ paths: [ChangedPath]) {
        let testSide: Set<PathClass> = [.test, .testSupport, .resourceOrSnapshot]
        testOnly = !paths.isEmpty
            && paths.allSatisfy { testSide.contains($0.pathClass) || $0.pathClass == .providerConfig }
        productionOnly = !paths.contains { testSide.contains($0.pathClass) }
    }
}
