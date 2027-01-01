@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// NO-4, EX-1, E39, E40: the rules a run leaves unevaluated, with their scope and reason, and the
/// per-finding annotations of a lossy channel.
@Suite("Disabled rules (NO-4, EX-1, E39, E40)")
struct DisabledRulesTests {
    static func list(_ rows: [MatrixRow], _ context: FindingsContext = Fixture.context()) -> [DisabledRule] {
        DisabledRules.list(rows: rows, context: context)
    }

    static func entry(_ list: [DisabledRule], scope: String) -> DisabledRule? {
        list.first { $0.scope == scope }
    }

    @Test("NO-4 acceptance: xctest rows list U6, U7, U9, U10, N5, N6, N7 and X5 with what the channel does not report")
    func xctestRows() throws {
        let rows = [Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], framework: "xctest")]
        let entry = try #require(Self.entry(Self.list(rows), scope: "xctest rows"))
        #expect(entry.rules == [.n05, .n06, .n07, .u06, .u07, .u09, .u10, .x05])
        #expect(entry.reason == "its channel does not report skips, expected failures, XPASS")
        let report = try Fixture.evaluate(rows).report
        #expect(FindingsProvenance.lines(report, linkage: nil).contains(
            "disabled (xctest rows): N5, N6, N7, U6, U7, U9, U10, X5: its channel does not report skips, "
                + "expected failures, XPASS"
        ))
    }

    @Test("Swift Testing rows disable nothing for their channel")
    func swiftTestingRows() {
        let rows = [Fixture.row(.unchanged, [.r00: .pass, .r11: .pass])]
        #expect(Self.entry(Self.list(rows), scope: "swift-testing rows") == nil)
    }

    @Test("E40: a framework with no listed channel is read as lossy, and the reason says so")
    func unknownFramework() throws {
        let rows = [Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], framework: "quick")]
        let entry = try #require(Self.entry(Self.list(rows), scope: "quick rows"))
        #expect(entry.rules == [.n01, .n05, .n06, .n07, .u06, .u07, .u09, .u10, .x05])
        #expect(entry.reason.hasSuffix("; channel unknown, read as lossy"))
        #expect(entry.reason.hasPrefix("its channel does not report skips, expected failures, XPASS, failure sites"))
    }

    @Test("E39: tier 0 lists each class's rules; X5 is listed at no tier")
    func tierZero() {
        let reason = "not evaluated at tier 0 (R01, R10 not run, EX-1)"
        #expect(DisabledRules.tierRules(.zero) == [
            DisabledRule(rules: [.n01, .n1i, .n02, .n03, .n06, .n07], scope: "new rows", reason: reason),
            DisabledRule(
                rules: [.m01, .m02, .m2s, .m03, .m04, .m05, .m06, .m07, .m08, .m10, .m11], scope: "modified rows",
                reason: reason
            ),
            DisabledRule(
                rules: [.s01, .s02, .s03, .s04, .s05, .s06, .u01, .u02, .u03, .u04, .u05, .u06, .u08, .u09, .u10],
                scope: "support-affected rows", reason: reason
            ),
            DisabledRule(rules: [.x01, .x1r, .x02, .x03, .x04], scope: "dropped and silenced rows", reason: reason),
        ])
    }

    @Test("E39: tier 1 still evaluates N1, N1i, N2, N3, N6 and N7; tier 2 disables nothing")
    func tierOne() {
        let one = DisabledRules.tierRules(.one)
        #expect(one.map(\.scope) == ["modified rows", "support-affected rows", "dropped and silenced rows"])
        let listed = Set(one.flatMap(\.rules))
        #expect(listed.isDisjoint(with: [.n01, .n1i, .n02, .n03, .n06, .n07, .x05]))
        #expect(one.allSatisfy { $0.reason == "not evaluated at tier 1 (R10 not run, EX-1)" })
        #expect(DisabledRules.tierRules(.two).isEmpty)
    }

    @Test("E39: at tier 0 a Silenced row reading R00 SKIPPED gets X5, and the header does not list X5")
    func tierZeroSilenced() throws {
        let row = Fixture.row(.silenced, [.r00: .skipped])
        let context = Fixture.context(tier: .zero)
        let outcome = try Fixture.evaluate([row], context: context)
        #expect(outcome.rows.first?.verdict?.primary == .x05)
        #expect(!outcome.report.disabled.contains { $0.rules.contains(.x05) })
        let text = MatrixRenderer.text(try ReportFixture.report([row], context: context), all: false)
        let header = text.split(separator: "\n").filter { $0.contains("disabled") }
        #expect(!header.isEmpty)
        #expect(header.allSatisfy { !$0.contains("X5") }, "\(header)")
        #expect(Self.list([row], Fixture.context(tier: .one)).allSatisfy { !$0.rules.contains(.x05) })
    }

    @Test("Linkage not built: the X1r line, and C4's static arm names the linkage reason")
    func linkageNotBuilt() throws {
        let list = Self.list([], Fixture.context(linkage: .notBuilt("x")))
        let x1r = try #require(list.first { $0.rules == [.x1r] })
        #expect(x1r.scope == "all")
        #expect(x1r.reason == "static linkage not built (x): every dropped P→R reads X1; N3 and X3 are not raised")
        let c04 = try #require(Self.entry(list, scope: "static arm"))
        #expect(c04.rules == [.c04])
        #expect(c04.reason == "static linkage not built (x)")
    }

    @Test("Built linkage with no module reach: C4 (static arm) reads no static manifest layout")
    func noModuleReach() throws {
        let linkage = LinkageReport(state: .built, hunks: [])
        let list = Self.list([], Fixture.context(linkage: linkage))
        let c04 = try #require(Self.entry(list, scope: "static arm"))
        #expect(c04.reason == "no static manifest layout")
        #expect(!list.contains { $0.rules == [.x1r] })
    }

    @Test("Built linkage whose hunks name no module: C4 (static arm) reads no production module touched")
    func noModuleTouched() throws {
        let id = Fixture.hunk("Sources/Lib/A.swift", 1, 2)
        let hunk = ProductionHunk(
            id: id, path: id.path, module: nil, change: .modified,
            spans: HunkSpans(preImage: LineSpan(start: 1, end: 2), postImage: LineSpan(start: 1, end: 2))
        )
        let untouched = LinkageReport(state: .built, hunks: [hunk], moduleReach: ModuleReach(reach: [:]))
        let c04 = try #require(Self.entry(Self.list([], Fixture.context(linkage: untouched)), scope: "static arm"))
        #expect(c04.reason == "no production module touched")
        var context = Fixture.context(linkage: untouched)
        context.outsidePaths = ["Packages/Money/Package.swift"]
        #expect(Self.entry(Self.list([], context), scope: "static arm")?.reason
            == "no production module touched in this package")
        let touched = Fixture.linkage(["t()": [id]])
        #expect(Self.entry(Self.list([], Fixture.context(linkage: touched)), scope: "static arm") == nil)
    }

    @Test("§16 (M1): C1a, C1b and C5 are disabled for every row: coverage not collected (M1)")
    func coverage() throws {
        let list = Self.list([])
        let entry = try #require(list.first { $0.rules == [.c1a, .c1b, .c05] })
        #expect(entry.scope == "all")
        #expect(entry.reason == "coverage not collected (M1)")
        #expect(Self.entry(list, scope: "coverage arm") == DisabledRule(
            rules: [.c04], scope: "coverage arm", reason: "coverage not collected (M1)"
        ))
    }

    @Test("E40: a P cell on a lossy channel is annotated passed-or-skipped; Swift Testing's is not")
    func passedOrSkipped() throws {
        let xctest = try Fixture.verdict(Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], framework: "xctest"))
        #expect(xctest.primary == .u01)
        #expect(xctest.primaryFinding.annotations == ["passed-or-skipped (xctest)"])
        let removed = try Fixture.verdict(Fixture.row(.dropped, [.r00: .pass, .r10: .pass], framework: "xctest"))
        #expect(removed.primary == .x02)
        #expect(FindingTableRenderer.findingText(removed) == "X2 Redundant removal · passed-or-skipped (xctest)")
        let swift = try Fixture.verdict(Fixture.row(.unchanged, [.r00: .pass, .r11: .pass]))
        #expect(swift.primaryFinding.annotations.isEmpty)
    }

    @Test("NO-4: an N1i on a channel that reports no failure site says so")
    func noSiteAnnotation() throws {
        var context = Fixture.context()
        context.capabilities = [
            FrameworkCapabilities(framework: "swift-testing", flags: Fixture.flags(lossy: false, assertionSite: false)),
        ]
        let verdict = try Fixture.verdict(Fixture.row(.new, [.r01: failA, .r11: .pass]), context: context)
        #expect(verdict.primary == .n1i)
        #expect(verdict.primaryFinding.annotations == ["failure site not reported on this channel (NO-4)"])
        let reported = try Fixture.verdict(Fixture.row(.new, [.r01: .fail(site: .setup), .r11: .pass]))
        #expect(reported.primary == .n1i)
        #expect(reported.primaryFinding.annotations.isEmpty)
    }
}
