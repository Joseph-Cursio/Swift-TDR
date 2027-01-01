import Gherkin
import SwiftParser
import SwiftSyntax
import TDReviewCore
import TDReviewSwiftProfile

/// A package's test files at the base and head revisions, and the change class each test gets (CL-1).
struct ClassificationWorld {
    static let testFile = "Tests/LedgerTests/LedgerTests.swift"

    private var files: [Revision: [String: String]] = [.base: [:], .head: [:]]
    private var rows: [ClassifiedRow]?

    /// The file at `path` in `revision`. Swift that doesn't parse fails the step: the comparison would read
    /// a repaired version of it, not the code the scenario shows.
    mutating func write(_ text: String, to path: String, at revision: Revision) throws {
        try expect(files[revision]?[path] == nil, "The scenario gives \(path) at \(revision.rawValue) twice.")
        let directories = path.split(separator: "/", omittingEmptySubsequences: false).dropLast()
        try expect(
            directories.count > 1 && directories.first == "Tests" && !directories.contains(""),
            "The scenario's files are under Tests/<target>, and \(path) isn't."
        )
        if path.hasSuffix(".swift") {
            try expect(!Parser.parse(source: text).hasError, "\(path) at \(revision.rawValue) doesn't parse.")
        }
        files[revision]?[path] = text
    }

    /// `When the tests are classified`: the inventories, changed paths and classifier `td-review classify` uses,
    /// with the files in memory instead of two commits.
    mutating func classify() throws {
        let base = files[.base] ?? [:]
        let head = files[.head] ?? [:]
        try expect(!base.isEmpty || !head.isEmpty, "The scenario gives no test file.")
        let (baseSources, headSources) = (Self.sources(base), Self.sources(head))
        let snapshots = SwiftTestInventory.snapshots(base: baseSources, head: headSources)
        let comparator = SwiftBodyComparator(base: baseSources, head: headSources)
        rows = ChangeClassifier(comparator: comparator).classify(
            base: snapshots.base,
            head: snapshots.head,
            changedPaths: SwiftClassification.changedPaths(
                base: base.mapValues { ContentHash.sha256($0) },
                head: head.mapValues { ContentHash.sha256($0) },
                packagePrefix: ""
            )
        ).rows
    }

    func requireRows() throws -> [ClassifiedRow] {
        guard let rows else {
            throw StepFailure("Nothing was classified yet: a When step comes before this.")
        }
        return rows
    }

    /// The Swift files; a resource counts only as a changed path.
    private static func sources(_ files: [String: String]) -> [SourceFile] {
        files.filter { $0.key.hasSuffix(".swift") }
            .map { SourceFile(path: $0.key, contents: $0.value) }
            .sorted { $0.path < $1.path }
    }
}
