/// The classification data the rules read (CL-1, CL-3, ID-5, §11.2), copied from
/// ``ClassifiedRow``. Every list is sorted, or in the order of the source (NFR-1).
public struct RowFacts: Hashable, Sendable, Codable {
    /// For assertive rows: the direction of the assertion change (M2, M2s).
    public var direction: AssertionDirection?
    /// Sorted by raw value.
    public var flags: [RowFlag]
    /// `possible-split` partners (X1r), sorted.
    public var links: [RowLink]
    /// What made the row Support-affected (NZ-1's support key), sorted.
    public var supportCauses: [SupportCause]
    /// `count:` budgets of the property checks (TQ-1's sampled wording, N3's "n shown").
    public var trialBudgets: [Int?]
    /// Newly added silence markers, for Silenced rows (SW-15).
    public var silenceMarkers: [String]
    /// E143: what the classifier read of an edit (CL-3), such as `== → >`, in its order.
    public var reasons: [String]
    /// E106: the other files with a changed helper the test folds or calls, sorted. Never
    /// encoded: the findings' where-to-look entries carry them (WL-1).
    public var changedHelperFiles: [String] = []
    /// E125: the support causes are only what a moved test reaches now (#42), and no support changed. Never encoded.
    public var isSupportReachedByMove = false
    /// E139: the functions that the test's checks may be in now. Never encoded: M2's finding names them.
    public var checksMovedInto: [String] = []
    /// E141: the test is still there, and the source alone shows that it never runs. Never encoded: X2 says so.
    public var isSwitchedOff = false
    /// E142: the new tests that may have replaced a dropped one. Never encoded: X2 and N3 name them.
    public var possibleReplacements: [TestKey] = []
    /// E142: the tests that may run a removed test's unchanged body now. Never encoded: X2 names them.
    public var callersOfItsBody: [TestKey] = []

    private enum CodingKeys: String, CodingKey {
        case direction, flags, links, supportCauses, trialBudgets, silenceMarkers, reasons
    }

    public init(
        direction: AssertionDirection? = nil,
        flags: [RowFlag] = [],
        links: [RowLink] = [],
        supportCauses: [SupportCause] = [],
        trialBudgets: [Int?] = [],
        silenceMarkers: [String] = [],
        reasons: [String] = [],
        changedHelperFiles: [String] = []
    ) {
        self.direction = direction
        self.flags = Array(Set(flags)).sorted { $0.rawValue < $1.rawValue }
        self.links = links.sorted()
        self.supportCauses = supportCauses.sorted()
        self.trialBudgets = trialBudgets
        self.silenceMarkers = silenceMarkers
        self.reasons = reasons
        self.changedHelperFiles = changedHelperFiles.sorted()
    }

    /// The facts of a classified row.
    public init(_ row: ClassifiedRow) {
        self.init(
            direction: row.direction,
            flags: Array(row.flags),
            links: row.links,
            supportCauses: row.supportCauses,
            trialBudgets: row.trialBudgets,
            silenceMarkers: row.silenceMarkers,
            reasons: row.reasons,
            changedHelperFiles: row.changedHelperFiles
        )
        isSupportReachedByMove = row.isSupportReachedByMove
        checksMovedInto = row.checksMovedInto
        isSwitchedOff = row.isSwitchedOff
        possibleReplacements = row.possibleReplacements
        callersOfItsBody = row.callersOfItsBody
    }

    /// The files of ``supportCauses``, once each and sorted, as NZ-1's support key lists them.
    var supportPaths: [String] {
        Set(supportCauses.map(\.path)).sorted()
    }

    /// §11.2: the test body reaches a property check that draws inputs at random.
    public var isRandomised: Bool {
        flags.contains(.randomisedInputs)
    }

    /// This set of facts with `flag` added.
    public func adding(_ flag: RowFlag) -> Self {
        var copy = self
        copy.flags = Array(Set(flags + [flag])).sorted { $0.rawValue < $1.rawValue }
        return copy
    }
}
