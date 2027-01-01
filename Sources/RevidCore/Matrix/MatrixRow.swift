/// One test's row of the behavior matrix (§6.6): its class and a cell per arm, R00 to R11.
public struct MatrixRow: Hashable, Sendable, Codable {
    public var key: TestKey
    /// The key at the base and at head; `nil` where the test does not exist (§6.6).
    public var baseKey: TestKey?
    public var headKey: TestKey?
    /// E119: the test as each tree declares it, which joins a run's results to the row; `nil` where the
    /// row was not built from a classification.
    public var baseTest: TestDeclaration?
    public var headTest: TestDeclaration?
    public var changeClass: ChangeClass
    public var framework: String
    public var file: String
    /// One cell per arm in `Arm.allCases` order. Arms outside the tier read `·`.
    public var cells: [ArmCell]
    /// FI-10: the row's determinate outcome differs between its old-code and new-code cells.
    public var changesOutcome: Bool
    /// The row's cells were rerun in fresh processes (EX-5).
    public var repeated: Bool
    /// EX-6: a pure cell's selection run and full run read different rule symbols.
    public var selectionDependent: Bool
    /// The classification data the rules read.
    public var facts: RowFacts
    /// ID-6: how the base test was matched to the head test; `nil` for New and Dropped rows.
    public var match: TestMatch?
    /// ID-4: the static case delta of a parameterised test; `nil` when the row has none.
    public var caseDelta: CaseDelta?
    /// The findings engine's verdict (FI-1); `nil` until the engine ran.
    public var verdict: RowVerdict?

    public init(
        key: TestKey,
        baseKey: TestKey?,
        headKey: TestKey?,
        changeClass: ChangeClass,
        framework: String,
        file: String,
        cells: [ArmCell],
        changesOutcome: Bool = false,
        repeated: Bool = false,
        selectionDependent: Bool = false,
        facts: RowFacts = RowFacts(),
        match: TestMatch? = nil,
        caseDelta: CaseDelta? = nil,
        verdict: RowVerdict? = nil,
        baseTest: TestDeclaration? = nil,
        headTest: TestDeclaration? = nil
    ) {
        self.key = key
        self.baseKey = baseKey
        self.headKey = headKey
        self.changeClass = changeClass
        self.framework = framework
        self.file = file
        self.cells = cells
        self.changesOutcome = changesOutcome
        self.repeated = repeated
        self.selectionDependent = selectionDependent
        self.facts = facts
        self.match = match
        self.caseDelta = caseDelta
        self.verdict = verdict
        self.baseTest = baseTest
        self.headTest = headTest
    }

    /// The key the test has in `arm`'s test tree.
    public func key(in arm: Arm) -> TestKey? {
        arm.tests == .base ? baseKey : headKey
    }

    /// The test as `arm`'s tree declares it (E119).
    public func declaration(in arm: Arm) -> TestDeclaration? {
        (arm.tests == .base ? baseTest : headTest) ?? key(in: arm).map { TestDeclaration(key: $0) }
    }

    /// The line of ``file`` on which the test starts, its attributes included; `nil` when not known.
    public var line: Int? {
        (headTest ?? baseTest)?.span?.start
    }

    /// Which row this is: rows can share a key (E119).
    public var identity: RowIdentity {
        RowIdentity(key: key, baseSpan: baseTest?.span, headSpan: headTest?.span)
    }

    /// The cell of `arm`.
    public func cell(_ arm: Arm) -> CellResult? {
        cells.first { $0.arm == arm }?.cell
    }

    /// The outcome of `arm`'s cell.
    public func outcome(_ arm: Arm) -> Outcome? {
        cell(arm)?.outcome
    }
}
