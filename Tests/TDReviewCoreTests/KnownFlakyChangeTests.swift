@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E128: the tests a pull request puts on the known-flaky list or takes off it are named, with their results.
@Suite("CF-2: a pull request's change to the known-flaky list is named")
struct KnownFlakyChangeTests {
    private static let added = "so once it is merged a regression there is only a note (CF-2)"
    private static let removed = "so once it is merged a change there is a finding again (CF-2)"

    @Test("The change is the pull request's own edits that the base doesn't have already")
    func change() {
        let plain = KnownFlakyChange(fork: ["a", "b"], base: ["a", "b"], head: ["b", "d", "c", "c"])
        #expect(plain == KnownFlakyChange(added: ["c", "d"], removed: ["a"], listed: ["a", "b"]))
        // The base's own edits since the fork: it added x and took b off.
        let moved = KnownFlakyChange(fork: ["a", "b"], base: ["a", "x"], head: ["a", "b"])
        #expect(moved.isEmpty)
        let both = KnownFlakyChange(fork: ["a"], base: ["b"], head: ["b"])
        #expect(both.isEmpty)
    }

    @Test("Each test is named with what it did: a new one in the hybrid, a dropped one in its old version")
    func results() {
        let rows = [
            Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "steady()"),
            Fixture.row(.new, [.r01: failA, .r11: .pass], name: "new()"),
            Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "gone()"),
        ]
        let change = KnownFlakyChange(
            added: ["LibTests.S/new()", "LibTests.S/steady()", "Typo/x()"], removed: ["LibTests.S/gone()"]
        )
        #expect(KnownFlakyChangeRenderer.warnings(change, rows: rows) == [
            "the PR puts 3 tests on the known-flaky list, \(Self.added); here, old code → new code: "
                + "LibTests.S/new() (FAIL@A → PASS), LibTests.S/steady() (PASS → PASS), "
                + "Typo/x() (TD-Review finds no such test)",
            "the PR takes 1 test off the known-flaky list, \(Self.removed); here, old code → new code: "
                + "LibTests.S/gone() (PASS → FAIL@A, deleted by the PR)",
        ])
        #expect(KnownFlakyChangeRenderer.warnings(KnownFlakyChange(), rows: rows).isEmpty)
    }

    @Test("A test that does something else in the full run says so: it gives a sign of being flaky")
    func fullRun() {
        var row = Fixture.row(.modifiedAssertive, [.r00: .pass, .r10: .pass, .r01: .pass, .r11: .pass], name: "a()")
        row.cells[row.cells.firstIndex { $0.arm == .r00 } ?? 0].fullRunCell = CellResult(outcome: failA)
        #expect(KnownFlakyChangeRenderer.warnings(KnownFlakyChange(added: ["LibTests.S/a()"]), rows: [row]).first?
            .hasSuffix(": LibTests.S/a() (PASS (full run: FAIL@A) → PASS)") == true)
    }

    @Test("Without a run the tests are named alone")
    func noRun() {
        #expect(KnownFlakyChangeRenderer.warnings(KnownFlakyChange(added: ["A/x()"])) == [
            "the PR puts 1 test on the known-flaky list, \(Self.added): A/x()",
        ])
    }

    @Test("A listed test that the pull request renames isn't new on the list, whether or not its old name stays there")
    func renamed() {
        var row = Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "now()")
        row.baseKey = Fixture.key("before()")
        let names = (before: "LibTests.S/before()", now: "LibTests.S/now()")
        let moved = KnownFlakyChange(fork: [names.before], base: [names.before], head: [names.now])
        #expect(KnownFlakyChangeRenderer.warnings(moved, rows: [row]).isEmpty)
        let kept = KnownFlakyChange(fork: [names.before], base: [names.before], head: [names.before, names.now])
        #expect(KnownFlakyChangeRenderer.warnings(kept, rows: [row]).isEmpty)
        let new = KnownFlakyChange(fork: [], base: [], head: [names.now])
        #expect(KnownFlakyChangeRenderer.warnings(new, rows: [row]).count == 1)
        // Its new name was on the list before the pull request, and stays there.
        let listed = [names.before, names.now]
        let early = KnownFlakyChange(fork: listed, base: listed, head: [names.now])
        #expect(KnownFlakyChangeRenderer.warnings(early, rows: [row]).isEmpty)
        let both = KnownFlakyChange(fork: listed, base: listed, head: [])
        #expect(!KnownFlakyChangeRenderer.warnings(both, rows: [row]).isEmpty)
        let off = KnownFlakyChange(fork: [names.before], base: [names.before], head: [])
        #expect(KnownFlakyChangeRenderer.warnings(off, rows: [row]).first?
            .hasSuffix(": LibTests.S/before() (PASS → PASS)") == true)
    }

    @Test("A silenced test has its old version's results")
    func silenced() {
        let row = Fixture.row(.silenced, [.r00: .pass, .r10: failA], name: "s()")
        let warnings = KnownFlakyChangeRenderer.warnings(KnownFlakyChange(added: ["LibTests.S/s()"]), rows: [row])
        #expect(warnings.first?.hasSuffix(": LibTests.S/s() (PASS → FAIL@A)") == true)
    }

    @Test("Invented names come last, so they can't push a test out of the ten")
    func invented() throws {
        let row = Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "real()")
        var report = try ReportFixture.report([row])
        var loaded = ConfigLoader.Loaded(config: TDReviewConfig(), file: .explicit(path: "x"), warnings: ["first"])
        loaded.knownFlakyChange = KnownFlakyChange(added: (10..<25).map { "A/t\($0)()" } + ["LibTests.S/real()"])
        report.warnings = ["last"]
        report.add(loaded)
        #expect(report.warnings.first == "first" && report.warnings.last == "last" && report.warnings.count == 3)
        let shown = MatrixRenderer.shownWarnings(report)[1]
        #expect(shown.contains("new code: LibTests.S/real() (PASS → PASS), A/t10() (TD-Review finds no such test)"))
        #expect(shown.hasSuffix(" +6 more (listed in --format json)"))
    }

    @Test("The text and the comment name ten and count the rest; the report's own warnings, for the JSON, name all")
    func shortened() throws {
        let names = (10..<22).map { "LibTests.S/t\($0)()" }
        var report = try ReportFixture.report([Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "a()")])
        let change = KnownFlakyChange(added: names)
        report.knownFlakyChange = change
        report.warnings = KnownFlakyChangeRenderer.warnings(change, rows: report.rows) + ["another"]
        #expect(report.warnings.first?.contains("t21()") == true)
        for text in [MatrixRenderer.text(report, all: false), MarkdownComment.render(report)] {
            #expect(text.contains("t19() (TD-Review finds no such test) +2 more (listed in --format json)\n"))
            #expect(!text.contains("t20()"))
            #expect(text.contains("another"))
        }
    }

    @Test("A name can't break the warning's line, or read as another test with a result")
    func hostileName() {
        let broken = KnownFlakyChangeRenderer.warnings(KnownFlakyChange(added: ["a\nwarning: b"])).first
        #expect(broken?.hasSuffix(#": "a\nwarning: b""#) == true)
        let forged = "A/c() (FLAKY(1/3) → PASS), A/d()"
        let line = KnownFlakyChangeRenderer.warnings(KnownFlakyChange(added: [forged]), rows: []).first
        #expect(line?.hasSuffix(": \"\(forged)\" (TD-Review finds no such test)") == true)
    }

    @Test("A long name is cut where a person reads it, by scalars, and whole in the JSON")
    func longName() throws {
        var report = try ReportFixture.report([Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "a()")])
        let name = "x" + String(repeating: "\u{301}", count: 5_000)
        var loaded = ConfigLoader.Loaded(config: TDReviewConfig(), file: .explicit(path: "x"), warnings: [])
        loaded.knownFlakyChange = KnownFlakyChange(added: [name])
        report.add(loaded)
        #expect(report.warnings.first?.contains(name) == true)
        #expect(try #require(MatrixRenderer.shownWarnings(report).first).unicodeScalars.count < 500)
        #expect("abc".shortened(to: 3) == "abc" && "abcd".shortened(to: 3) == "ab…")
    }
}
