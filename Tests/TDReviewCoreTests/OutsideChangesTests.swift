import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

/// E137: the changed files outside the package that the report is about.
@Suite("E137: files that changed outside the package")
struct OutsideChangesTests {
    private static let money = "Packages/Money/Sources/Money/Money.swift"

    /// The report of a pull request that changes a test file of the package, and `outside`.
    private static func report(_ rows: [MatrixRow], outside: [String]) throws -> MatrixReport {
        var context = ReportFixture.testOnly(Fixture.context(linkage: Fixture.linkage([:])))
        context.outsidePaths = outside
        var report = try ReportFixture.report(rows, context: context)
        report.outsidePaths = outside
        report.warnings = [ClassificationDisclosures.outsideWarning(outside)].compactMap(\.self)
        return report
    }

    private static let moved = Fixture.row(
        .unchanged, [.r00: .pass, .r11: .fail(site: .assertion)], name: "moved()"
    )

    @Test("Git's list has added, changed, deleted and renamed files and submodules, but none of the package's own")
    func listed() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        for path in ["Kit/A.swift", "Kit2/Same.swift", "Kit2/Changed.swift", "Kit2/Gone.swift", "Kit2/Old.swift"] {
            try fixture.write(path, "// \(path)\n")
        }
        try fixture.write("Kit2/run.sh", "true\n")
        let base = try fixture.commit("base")
        try fixture.write("Kit/A.swift", "// new\n")
        try fixture.write("Kit2/Changed.swift", "// new\n")
        try fixture.write("with space é.md", "new\n")
        try fixture.git("rm", "-q", "Kit2/Gone.swift")
        try fixture.git("mv", "Kit2/Old.swift", "Kit2/New.swift")
        try fixture.git("add", "-A")
        // The mode alone changes here, and the package's own files have no such change either.
        try fixture.git("update-index", "--chmod=+x", "Kit2/run.sh")
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(base),Vendor")
        try fixture.stageRawPath([0x62, 0xFF], contents: "raw")
        let head = try fixture.commitIndex("head")

        #expect(try fixture.repository.changedPaths(base, head, outside: "./Kit/") == [
            "Kit2/Changed.swift", "Kit2/Gone.swift", "Kit2/New.swift", "Kit2/Old.swift", "Vendor", "b\\377",
            "with space é.md",
        ])
        #expect(try fixture.repository.changedPaths(base, head, outside: "").isEmpty)
        #expect(try fixture.repository.changedPaths(head, head, outside: "Kit").isEmpty)
    }

    @Test("It has a submodule that git is told to ignore, and a link that became a file with the same text")
    func ignoredOrRetyped() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write(".gitmodules", "[submodule \"Vendor\"]\n\tpath = Vendor\n\turl = ./v\n\tignore = all\n")
        try fixture.symlink("Money/A.swift", to: "B.swift")
        try fixture.write("Kit/A.swift", "// kit\n")
        let first = try fixture.commit("first")
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(first),Vendor")
        let base = try fixture.commitIndex("base")
        try fixture.git("update-index", "--cacheinfo", "160000,\(base),Vendor")
        let text = try fixture.git(["hash-object", "-w", "--stdin"], input: Data("B.swift".utf8))
        try fixture.git("update-index", "--cacheinfo", "100644,\(text),Money/A.swift")
        let head = try fixture.commitIndex("head")
        #expect(try fixture.repository.changedPaths(base, head, outside: "Kit") == ["Money/A.swift", "Vendor"])
    }

    @Test("The package's own folder isn't outside it when it was a submodule or a link before")
    func packageFolder() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Money/A.swift", "// money\n")
        let first = try fixture.commit("first")
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(first),Packages/Kit")
        let base = try fixture.commitIndex("base")
        try fixture.git("rm", "-q", "--cached", "Packages/Kit")
        try fixture.write("Packages/Kit/A.swift", "// kit\n")
        let head = try fixture.commit("head")
        #expect(try fixture.repository.changedPaths(base, head, outside: "Packages/Kit").isEmpty)
    }

    @Test("The warning names three files and counts the others; the JSON's has all of them")
    func warning() throws {
        #expect(ClassificationDisclosures.outsideWarning([]) == nil)
        let paths = ["A/1.swift", "A/2.swift", "A/3.swift", "A/4.swift", "A/5.swift"]
        let report = try Self.report([Self.moved], outside: paths)
        #expect(report.warnings == [
            "5 changed files are outside this package, whose tests may run them; only the package's own are judged "
                + "(IN-6): " + paths.joined(separator: ", "),
        ])
        #expect(MatrixRenderer.shownWarnings(report) == [
            "5 changed files are outside this package, whose tests may run them; only the package's own are judged "
                + "(IN-6): A/1.swift, A/2.swift, A/3.swift, … (2 more, listed in --format json's warnings)",
        ])
        let hunks = HunkViewRenderer.lines(report, all: false)
        #expect(hunks.last == "  changed outside this package: A/1.swift, A/2.swift, A/3.swift, … (2 more)")
    }

    @Test("C2 and C3 speak of this package, and say that other files changed, in the terminal and in the comment")
    func runFindings() throws {
        let report = try Self.report([Self.moved], outside: [Self.money, "README.md"])
        let line = "Run: C2 Only tests changed in this package, yet outcomes moved (suspicious): 1 test(s) read "
            + "differently in R00 and R11; 2 files outside this package changed too · C3 Only tests changed in this "
            + "package (neutral): 2 files outside this package changed too"
        #expect(MatrixRenderer.text(report, all: false).contains("\n\(line)\n"))
        let comment = MarkdownComment.render(report)
        #expect(comment.contains("Only tests changed in this package, yet outcomes moved"))
        #expect(comment.contains(Self.money))
        for text in [comment, MatrixRenderer.text(report, all: true, fullProvenance: true)] {
            #expect(!text.contains("Test-only"))
        }
    }

    @Test("With no such file, every word stays as it was")
    func nothingOutside() throws {
        let text = MatrixRenderer.text(try Self.report([Self.moved], outside: []), all: false)
        #expect(text.contains("C3 Test-only PR (neutral)") && !text.contains("this package"))
    }

    @Test("X2 stays suspicious: the package's own tests lost one, and nothing shown explains it")
    func removedTest() throws {
        let row = Fixture.row(.dropped, [.r00: .pass, .r10: .pass], name: "gone()")
        let report = try Self.report([row], outside: [Self.money])
        let finding = try #require(report.rows.first?.verdict?.primaryFinding)
        #expect(finding.rule == .x02 && finding.level == .suspicious)
        #expect(finding.escalation == "the PR has no production diff in this package")
    }

    @Test("A path can't reorder the line that names it")
    func quoted() throws {
        let report = try Self.report([Self.moved], outside: ["A/\u{202E}tfiws.exe"])
        for text in [MatrixRenderer.text(report, all: false), MarkdownComment.render(report)] {
            #expect(!text.contains("\u{202E}") && text.contains("A/\\342\\200\\256tfiws.exe"))
        }
    }
}
