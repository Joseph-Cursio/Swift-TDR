import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

@Suite("Classification disclosures and warnings (RP-1, NFR-23, IN-6, D18)")
struct ClassificationDisclosuresTests {
    private static let notBuilt =
        "not built: classifier contradiction (CL-8, needs outcomes), manual matching (ID-7), "
            + "commit chaining (ID-8), production diff summary (CL-7)"

    /// D19, finding 30/32: the SW-10 line is gone (the layout reports SW-10 itself); the
    /// CL-8 / ID-7 / ID-8 / CL-7 line is always last before the notes.
    private static let alwaysShown = [
        "rename matching: identical bodies only (SW-18 not built)",
        "support scope: target (over-approximated, CL-2)",
        notBuilt,
    ]

    private static let everyLine = [
        "rename matching: identical bodies only (SW-18 not built)",
        "support scope: target (over-approximated, CL-2)",
        "Package.swift changed: every test is Support-affected (declaration diff not built, SW-9)",
        "snapshot changes read as Support-affected (Expectation-rerecorded not built, CL-4)",
        "parameterised tests: one row each; case deltas counted only when arguments are array literals (ID-4)",
        "property-test seeds cannot be pinned without a source edit (§12.6, OQ-19): an outcome difference "
            + "on a randomised row may come from redrawn inputs, not the code",
        "silence markers for property tests not built (SW-15, P1)",
        "#if conditions are not evaluated; config-dependent rows may not build at either revision "
            + "(CL-6, SW-17 not built)",
        "property-test harness literals read as inputs; trial-budget directions not built (SW-16b, gated on VA-9)",
        notBuilt,
    ]

    /// `alwaysShown` with `extra` inserted before the trailing not-built line.
    private static func shown(with extra: [String]) -> [String] {
        Array(alwaysShown.dropLast()) + extra + [notBuilt]
    }

    @Test("Three lines are always shown, in order, even with nothing to classify")
    func alwaysShownLines() {
        let result = Fixture.classify(base: InventorySnapshot(), head: InventorySnapshot())
        #expect(result.disclosures == Self.alwaysShown)
        #expect(result.rows.isEmpty)
        #expect(result.warnings.isEmpty)
    }

    @Test("Every conditional line appears in the fixed order when its condition holds")
    func everyConditionalLine() {
        let result = Fixture.classify(
            base: InventorySnapshot(entries: [Fixture.entry("p()", flags: [.randomisedInputs])]),
            head: InventorySnapshot(entries: [
                Fixture.entry("p()", flags: [.randomisedInputs]),
                Fixture.entry("q(x:)", arguments: ArgumentsFacts(text: "[1]", caseCount: 1, caseValues: ["1"])),
                Fixture.entry("r()", flags: [.configDependent]),
            ]),
            changedPaths: [
                Fixture.path("Tests/LedgerTests/__Snapshots__/p.1.png", .resourceOrSnapshot, module: Fixture.module),
                Fixture.path("Package.swift", .manifest),
            ]
        )
        #expect(result.disclosures == Self.everyLine)
    }

    @Test("Finding 30: a config-dependent row discloses CL-6; a property test discloses §12.10, SW-15 and SW-16b")
    func configAndPropertyDisclosures() {
        let config = Fixture.classifyPair(
            base: Fixture.entry("macOnly()", flags: [.configDependent]),
            head: Fixture.entry("macOnly()", flags: [.configDependent])
        )
        #expect(config.disclosures == Self.shown(with: [ClassificationDisclosures.configDependent]))

        let property = Fixture.classifyPair(
            base: Fixture.entry("identity()", flags: [.randomisedInputs], trialBudgets: [1_000]),
            head: Fixture.entry("identity()", body: "cut", flags: [.randomisedInputs], trialBudgets: [5])
        )
        #expect(property.disclosures == Self.shown(with: [
            ClassificationDisclosures.seedsUnpinned,
            ClassificationDisclosures.propertySilenceMarkers,
            ClassificationDisclosures.harnessLiterals,
        ]))
    }

    /// An entry whose body holds one opaque assertion-like call named `name` (D12).
    private static func entry(calling name: String, _ testName: String = "laws()") -> InventoryEntry {
        var entry = Fixture.entry(testName)
        let fact = AssertionFact(
            kind: name,
            strength: .expect,
            relation: "opaque",
            expected: [],
            subject: "\(name) ( for : Money . self )",
            tolerance: nil,
            isConditional: false,
            isSwallowed: false
        )
        entry.body.assertions = [fact]
        return entry
    }

    @Test("D16: a check…PropertyLaws( call at either revision is disclosed, after SW-16b and before not-built")
    func propertyLawsDisclosure() {
        let headOnly = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(entries: [Self.entry(calling: "checkEquatablePropertyLaws")])
        )
        #expect(headOnly.disclosures == Self.shown(with: [ClassificationDisclosures.propertyLawsChecks]))
        let baseOnly = Fixture.classify(
            base: InventorySnapshot(entries: [Self.entry(calling: "checkHashablePropertyLaws")]),
            head: InventorySnapshot()
        )
        #expect(baseOnly.disclosures == Self.shown(with: [ClassificationDisclosures.propertyLawsChecks]))

        var randomised = Self.entry(calling: "checkCodablePropertyLaws")
        randomised.flags = [.randomisedInputs]
        let both = Fixture.classifyPair(base: randomised, head: randomised)
        #expect(both.disclosures == Self.shown(with: [
            ClassificationDisclosures.seedsUnpinned,
            ClassificationDisclosures.propertySilenceMarkers,
            ClassificationDisclosures.harnessLiterals,
            ClassificationDisclosures.propertyLawsChecks,
        ]))
    }

    @Test("D16: other check… calls are not SwiftPropertyLaws checks", arguments: [
        "checkInvariants", "checkPropertyLaws", "expectPropertyLaws", "checkPropertyLawsHelper",
    ])
    func otherChecksNotDisclosed(name: String) {
        let result = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(entries: [Self.entry(calling: name)])
        )
        #expect(!result.disclosures.contains(ClassificationDisclosures.propertyLawsChecks))
    }

    @Test("Finding 30/32: CL-8, ID-7, ID-8 and CL-7 are disclosed on every run; SW-10 is not a fixed line")
    func notBuiltAlwaysShown() {
        let result = Fixture.classifyPair(base: Fixture.entry("a()"), head: Fixture.entry("a()", body: "edited"))
        #expect(result.disclosures.last == ClassificationDisclosures.notBuilt)
        #expect(!result.disclosures.contains { $0.contains("SW-10") })
        for id in ["CL-8", "ID-7", "ID-8", "CL-7"] {
            #expect(ClassificationDisclosures.notBuilt.contains(id))
        }
    }

    @Test("Snapshot notes from both revisions follow the fixed lines, deduplicated and sorted")
    func snapshotNotesAppended() {
        let result = Fixture.classify(
            base: InventorySnapshot(notes: ["zeta note", "alpha note"]),
            head: InventorySnapshot(notes: ["alpha note", "mid note"])
        )
        #expect(result.disclosures == Self.alwaysShown + ["alpha note", "mid note", "zeta note"])
    }

    @Test("Package.swift changed is disclosed for version-specific manifests, not for Package.resolved")
    func manifestDisclosure() {
        let versioned = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(),
            changedPaths: [Fixture.path("Package@swift-6.0.swift", .manifest)]
        )
        #expect(versioned.disclosures == Self.shown(with: [Self.everyLine[2]]))

        let resolved = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(),
            changedPaths: [Fixture.path("Package.resolved", .manifest)]
        )
        #expect(resolved.disclosures == Self.alwaysShown)
    }

    @Test("A resource without a module is not disclosed as a snapshot change")
    func snapshotDisclosureNeedsModule() {
        let result = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(),
            changedPaths: [Fixture.path("assets/logo.png", .resourceOrSnapshot)]
        )
        #expect(result.disclosures == Self.alwaysShown)
    }

    @Test("A parameterised test on the base side only is disclosed")
    func parameterisedBaseOnly() {
        let result = Fixture.classify(
            base: InventorySnapshot(entries: [
                Fixture.entry("q(x:)", arguments: ArgumentsFacts(text: "x", caseCount: nil, caseValues: nil)),
            ]),
            head: InventorySnapshot()
        )
        #expect(result.disclosures == Self.shown(with: [Self.everyLine[4]]))
    }

    @Test("Unclassified paths give one warning line, sorted")
    func unclassifiedPathsWarning() {
        let result = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(),
            changedPaths: [
                Fixture.path("tools/z.sh", .other),
                Fixture.path("Sources/Ledger/Ledger.swift", .production),
                Fixture.path("a.weird", .other, change: .added),
            ]
        )
        #expect(result.warnings == ["2 changed path(s) not classified (IN-6): a.weird, tools/z.sh"])
    }

    @Test("No unclassified paths, no warning")
    func noWarningWithoutOtherPaths() {
        let result = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(),
            changedPaths: [Fixture.path("Sources/Ledger/Ledger.swift", .production)]
        )
        #expect(result.warnings.isEmpty)
    }

    @Test("Changed paths come back sorted by path, every one kept")
    func changedPathsSorted() {
        let result = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(),
            changedPaths: [
                Fixture.path("z.txt", .other),
                Fixture.path("Package.swift", .manifest),
                Fixture.path("Sources/A.swift", .production),
            ]
        )
        #expect(result.changedPaths.map(\.path) == ["Package.swift", "Sources/A.swift", "z.txt"])
    }

    @Test("A key colliding in both snapshots is warned about once")
    func collisionWarnedOnce() {
        let colliding = [
            Fixture.entry("check(_:)", line: 1, body: "one"),
            Fixture.entry("check(_:)", line: 9, body: "two"),
        ]
        let result = Fixture.classify(
            base: InventorySnapshot(entries: colliding),
            head: InventorySnapshot(entries: colliding),
            changedPaths: [Fixture.path("x", .other)]
        )
        #expect(result.warnings == [
            "1 changed path(s) not classified (IN-6): x",
            "key collides after tie-breaking: LedgerTests.LedgerSuite/check(_:) (Tests/LedgerTests/LedgerSuite.swift)",
        ])
        #expect(result.rows.count == 2)
        #expect(result.rows.allSatisfy { $0.changeClass == .unchanged })
    }

    @Test("No disclosure or warning template implies a bill of health (FI-9)")
    func denyList() {
        let warnings = [
            "2 changed path(s) not classified (IN-6): a, b",
            "key collides after tie-breaking: LedgerTests.LedgerSuite/check(_:)",
        ]
        for line in Self.everyLine + warnings + [ClassificationDisclosures.propertyLawsChecks] {
            #expect(DenyList.violations(in: line).isEmpty, "\(line)")
        }
    }

    @Test("The public constants match the exact disclosure strings")
    func publicConstants() {
        #expect([
            ClassificationDisclosures.renameMatching,
            ClassificationDisclosures.supportScope,
            ClassificationDisclosures.manifestChanged,
            ClassificationDisclosures.snapshotChanges,
            ClassificationDisclosures.parameterised,
            ClassificationDisclosures.seedsUnpinned,
            ClassificationDisclosures.propertySilenceMarkers,
            ClassificationDisclosures.configDependent,
            ClassificationDisclosures.harnessLiterals,
            ClassificationDisclosures.notBuilt,
        ] == Self.everyLine)
    }
}
