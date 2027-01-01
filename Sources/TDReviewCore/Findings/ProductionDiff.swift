/// E47: whether the PR changes production code, read from IN-6's changed paths, from which files keep their code (E129)
/// and from the names of documents that only describe the package (E131).
public struct ProductionDiff: Hashable, Sendable, Codable {
    /// Every changed path is test, test-support, resource/snapshot or provider config (C3), a production file whose
    /// code stays the same, or one of ``documents``, and one at least is of the first four. Manifest and other
    /// unclassified paths count as possible production changes.
    public var testOnly: Bool
    /// The changed production files whose code stays the same: only comments or spacing differ (E129).
    public var sameCodeFiles: Int
    /// Which of ``documentNames`` changed at the package root (E131): TD-Review's words and not the paths, which the
    /// repository supplies and the comment's `Run:` line prints as prose (NFR-14).
    public var documents: [String]
    /// No test, test-support or resource/snapshot path changed.
    public var productionOnly: Bool

    /// `sameCode` has the changed production files that differ only in comments and spacing.
    public init(_ paths: [ChangedPath], sameCode: Set<String> = []) {
        let testSide: Set<PathClass> = [.test, .testSupport, .resourceOrSnapshot]
        let unchanged = paths.filter { $0.pathClass == .production && sameCode.contains($0.path) }
        let described = paths.filter { $0.pathClass == .other && Self.document($0.path) != nil }
        sameCodeFiles = unchanged.count
        let changed = Set(described.compactMap { Self.document($0.path) })
        documents = Self.documentNames.filter(changed.contains)
        let others = Set(paths).subtracting(unchanged).subtracting(described)
        testOnly = !others.isEmpty
            && others.allSatisfy { testSide.contains($0.pathClass) || $0.pathClass == .providerConfig }
        productionOnly = !paths.contains { testSide.contains($0.pathClass) }
    }

    /// Why there is no production diff although other files than the tests' changed; `nil` when none did.
    var uncountedNote: String? {
        var parts: [String] = []
        if sameCodeFiles > 0 {
            let files = "\(sameCodeFiles) production file\(sameCodeFiles == 1 ? "" : "s")"
            parts.append("only comments or spacing change in \(files)")
        }
        if !documents.isEmpty {
            parts.append("a change to \(documents.joined(separator: " and ")) isn't counted")
        }
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }

    private static let documentNames = ["README", "CHANGELOG", "LICENSE"]

    /// Which of ``documentNames`` the file at `path`, relative to the package root, is: one there, in any letter case
    /// and with any extension but Swift's.
    private static func document(_ path: String) -> String? {
        let parts = path.uppercased().split(separator: ".", omittingEmptySubsequences: false)
        guard !path.contains("/"), parts.last != "SWIFT" else {
            return nil
        }
        return documentNames.first { $0 == parts[0] }
    }
}
