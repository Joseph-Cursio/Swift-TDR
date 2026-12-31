/// CL-7's production hunks and WL-1's links, as the findings engine reads them (E44–E46).
public struct LinkageReport: Hashable, Sendable, Codable {
    public var state: LinkageState
    /// Sorted by ``HunkID``.
    public var hunks: [ProductionHunk]
    /// Rows with at least one link, sorted by key.
    public var rows: [RowHunkLinks]
    /// X3: dropped or silenced rows with an R10 DNC(unit) cell, sorted by key.
    public var diagnostics: [RowDiagnosticHunks]
    /// `nil` under the convention fallback (a non-static manifest): no module filter, no C4.
    public var moduleReach: ModuleReach?
    /// Production-module disclosures from the linkage, e.g. the convention fallback.
    public var disclosures: [String]
    /// E129: the changed production files that differ only in comments and spacing, sorted.
    public var sameCodeFiles: [String]

    public init(
        state: LinkageState,
        hunks: [ProductionHunk] = [],
        rows: [RowHunkLinks] = [],
        diagnostics: [RowDiagnosticHunks] = [],
        moduleReach: ModuleReach? = nil,
        disclosures: [String] = [],
        sameCodeFiles: [String] = []
    ) {
        self.state = state
        self.hunks = hunks.sorted()
        self.rows = rows.sorted()
        self.diagnostics = diagnostics.sorted()
        self.moduleReach = moduleReach
        self.disclosures = disclosures
        self.sameCodeFiles = sameCodeFiles.sorted()
    }

    /// Linkage that did not run, with why.
    public static func notBuilt(_ reason: String) -> Self {
        Self(state: .notBuilt(reason: reason))
    }

    /// The links of `key`, empty when it has none.
    public func links(of key: TestKey) -> [HunkLink] {
        rows.first { $0.key == key }?.links ?? []
    }

    /// The links of `row`, of `changeClass`: its entry of that class, else one that names
    /// no class (WL-1, E46, E119). The links are built before any test runs, so a row CL-8 made
    /// Modified-assertive has its entry under Modified-structural (E117).
    public func links(of row: RowIdentity, changeClass: ChangeClass) -> [HunkLink] {
        let candidates = rows.filter { $0.row.matches(row) }
        let exact = candidates.first { $0.changeClass == changeClass }
        let reclassified = changeClass == .modifiedAssertive
            ? candidates.first { $0.changeClass == .modifiedStructural } : nil
        return (exact ?? reclassified ?? candidates.first { $0.changeClass == nil })?.links ?? []
    }

    /// The diagnostic hunks of `row`; `nil` when the row has no R10 DNC(unit) diagnostics recorded.
    public func diagnosticHunks(of row: RowIdentity) -> [HunkID]? {
        diagnostics.first { $0.row.matches(row) }?.hunks
    }
}
