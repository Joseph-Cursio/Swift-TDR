import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Classifies two in-memory revisions of a package's test files, without git: the
/// snapshots come from ``SwiftTestInventory/snapshots(base:head:)`` (with E106's folded
/// assertion helpers, as classification reads them), the changed paths from
/// ``SwiftClassification/changedPaths(base:head:packagePrefix:)``, and the rows from the
/// core classifier with ``SwiftBodyComparator``.
enum RevisionPairFixture {
    /// Every row, by key, for `base` → `head` (`[path: contents]`). With `readsDeclarations` a renamed declaration is
    /// told from another one, as in the commands.
    static func classify(
        base: [String: String],
        head: [String: String],
        supportScope: SupportScope = .target,
        readsDeclarations: Bool = false
    ) -> ClassificationResult {
        let (baseSnapshot, headSnapshot) = SwiftTestInventory.snapshots(base: files(base), head: files(head))
        let paths = SwiftClassification.changedPaths(
            base: base.mapValues { ContentHash.sha256($0) },
            head: head.mapValues { ContentHash.sha256($0) },
            packagePrefix: ""
        )
        let comparator = readsDeclarations
            ? SwiftBodyComparator(base: files(base), head: files(head)) : SwiftBodyComparator()
        return ChangeClassifier(comparator: comparator).classify(
            base: baseSnapshot,
            head: headSnapshot,
            changedPaths: paths,
            supportScope: supportScope
        )
    }

    /// The row whose key description is `key`.
    static func row(
        _ key: String,
        in result: ClassificationResult,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> ClassifiedRow {
        let rows = result.rows.filter { $0.key.description == key }
        try #require(
            rows.count == 1,
            "expected one row \(key), rows: \(result.rows.map(\.key.description))",
            sourceLocation: sourceLocation
        )
        return try #require(rows.first, sourceLocation: sourceLocation)
    }

    /// One file as a revision.
    static func classifyFile(
        _ path: String,
        base: String,
        head: String
    ) -> ClassificationResult {
        classify(base: [path: base], head: [path: head])
    }

    private static func files(_ contents: [String: String]) -> [SourceFile] {
        contents.keys.sorted().map { SourceFile(path: $0, contents: contents[$0] ?? "") }
    }
}
