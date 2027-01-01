/// One test's reading from one run: a ``CellResult`` or the reason there is none.
public struct TestRunResult: Hashable, Sendable, Codable {
    public var key: TestKey
    /// The runner's own ID, location suffix included (SW-5 strips it from ``key``).
    public var runnerID: String
    /// The test's file, relative to the package root where possible: it breaks key
    /// collisions (SW-5a) when the reading is joined to the inventory.
    public var file: String?
    /// The line of ``file`` the runner gives for the test's declaration: it tells apart declarations that
    /// share a key and a file (E119). `nil` when the runner gives none (XCTest).
    public var line: Int?
    /// Set when the run gave an outcome.
    public var cell: CellResult?
    /// Set when it did not (exactly one of ``cell`` and ``unresolved`` is set).
    public var unresolved: UnresolvedReason?

    public init(key: TestKey, runnerID: String, file: String?, cell: CellResult, line: Int? = nil) {
        self.key = key
        self.runnerID = runnerID
        self.file = file
        self.line = line
        self.cell = cell
        self.unresolved = nil
    }

    public init(key: TestKey, runnerID: String, file: String?, unresolved: UnresolvedReason, line: Int? = nil) {
        self.key = key
        self.runnerID = runnerID
        self.file = file
        self.line = line
        self.cell = nil
        self.unresolved = unresolved
    }

    public var placed: PlacedTest { PlacedTest(key: key, file: file, line: line) }

    /// The outcome, if the run gave one.
    public var outcome: Outcome? { cell?.outcome }

    /// NFR-1: results sort by key, then file, then runner ID.
    public static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.key != rhs.key { return lhs.key < rhs.key }
        if lhs.file != rhs.file { return (lhs.file ?? "") < (rhs.file ?? "") }
        return lhs.runnerID < rhs.runnerID
    }
}
