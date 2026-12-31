/// E47: whether the PR changes production code, read from IN-6's changed paths and from which files keep their code
/// (E129).
public struct ProductionDiff: Hashable, Sendable, Codable {
    /// Every changed path is test, test-support, resource/snapshot or provider config (C3), or a production file whose
    /// code stays the same, and one at least isn't such a file. Manifest and unclassified paths count as possible
    /// production changes.
    public var testOnly: Bool
    /// The changed production files whose code stays the same: only comments or spacing differ (E129).
    public var sameCodeFiles: Int
    /// No test, test-support or resource/snapshot path changed.
    public var productionOnly: Bool

    /// `sameCode` has the changed production files that differ only in comments and spacing.
    public init(_ paths: [ChangedPath], sameCode: Set<String> = []) {
        let testSide: Set<PathClass> = [.test, .testSupport, .resourceOrSnapshot]
        let unchanged = paths.filter { $0.pathClass == .production && sameCode.contains($0.path) }
        sameCodeFiles = unchanged.count
        let others = Set(paths).subtracting(unchanged)
        testOnly = !others.isEmpty
            && others.allSatisfy { testSide.contains($0.pathClass) || $0.pathClass == .providerConfig }
        productionOnly = !paths.contains { testSide.contains($0.pathClass) }
    }

    /// Why there is no production diff although production files changed; `nil` when none did.
    var sameCodeNote: String? {
        guard sameCodeFiles > 0 else {
            return nil
        }
        return "only comments or spacing change in \(sameCodeFiles) production file\(sameCodeFiles == 1 ? "" : "s")"
    }
}
