import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture
private typealias Head = HeadFailureFixture

/// E100 in RP-2's headline, TQ-6's lead, RP-4's comment and RP-5's document.
@Suite("E100: a head whose build failed, in the reports")
struct HeadBuildFailureRenderingTests {
    static let headLine = "Head build failed (R11 build-failed): Package.swift does not build; "
        + "no change of outcome is counted"
    static let diagnosticLine = "  Package.swift:56:8: 'treatAllWarnings(as:_:)' is unavailable"
    static let leadLine = "lead: head build failed, no change of outcome counted: hunk view first"

    static func report(_ arms: [ArmResult] = Head.driftArms(), baseBroken: String? = nil) throws -> MatrixReport {
        let rows = (0..<2).map { Head.driftRow("s\($0)()") }
        return try ReportFixture.report(rows, context: Head.context(arms, baseBroken: baseBroken))
    }

    @Test("RP-2: the head line comes first with its diagnostic indented, no k line, the lead last")
    func headline() throws {
        let report = try Self.report()
        let findings = try #require(report.findings)
        let lines = HeadlineRenderer.lines(findings, baseBroken: nil)
        #expect(Array(lines.prefix(3)) == [
            Self.headLine, Self.diagnosticLine, "2 indeterminate · held: 0; whether they execute the change: unknown",
        ])
        #expect(lines.last == Self.leadLine)
        #expect(!lines.contains { $0.contains("change outcome between old and new code") })
        let text = MatrixRenderer.text(report, all: false)
        #expect(text.hasPrefix(Self.headLine + "\n" + Self.diagnosticLine + "\n"))
        #expect(text.contains("×2 R11 DNC(target)"))
        // The provenance keeps the arm line and its diagnostics (E93).
        #expect(text.contains("  R11: build-failed (Package.swift does not build)\n"))
    }

    @Test("RP-2: under B1 and a failed head build, B1 first, then the head line; the lead gives B1's reason")
    func baseAndHead() throws {
        let arms = [
            ArmResult(arm: .r00, status: .buildFailed, statusDetail: "Sources/Lib/A.swift does not build"),
            ArmResult(arm: .r01, status: .notRun, statusDetail: "base broken (EX-13): the base does not build"),
            ArmResult(arm: .r10, status: .notRun, statusDetail: "base broken (EX-13): the base does not build"),
            ArmResult(arm: .r11, status: .buildFailed, statusDetail: Head.detail, buildDiagnostics: [Head.diagnostic]),
        ]
        let rows = [Fixture.row(.unchanged, [.r00: .dncTarget, .r11: .dncTarget])]
        let report = try ReportFixture.report(rows, context: Head.context(arms, baseBroken: "the base does not build"))
        let findings = try #require(report.findings)
        #expect(findings.headBroken?.arms == [.r11])
        let lines = HeadlineRenderer.lines(findings, baseBroken: report.headline.baseBroken)
        #expect(Array(lines.prefix(3)) == [
            "Base broken (B1): the base does not build; no change of outcome is counted", Self.headLine,
            Self.diagnosticLine,
        ])
        #expect(!lines.contains { $0.contains("change outcome between old and new code") })
        #expect(lines.last == "lead: base broken (B1), no change of outcome counted: hunk view first")
        #expect(report.rows.first?.verdict?.primary == .b01)
    }

    @Test("RP-2: without a diagnostic the head line stands alone")
    func noDiagnostic() throws {
        let stopped = "the build showed no progress for 600 s and was stopped"
        let report = try Self.report(Head.driftArms(detail: stopped, diagnostics: []))
        let lines = HeadlineRenderer.lines(try #require(report.findings), baseBroken: nil)
        #expect(lines.first == "Head build failed (R11 build-failed): \(stopped); no change of outcome is counted")
        #expect(lines[1] == "2 indeterminate · held: 0; whether they execute the change: unknown")
    }

    @Test("RP-2: the report without findings prints the head lines after B1 and leaves out k")
    func noFindings() throws {
        var report = try Self.report()
        report.findings = nil
        let text = MatrixRenderer.text(report, all: false)
        #expect(text.hasPrefix(Self.headLine + "\n" + Self.diagnosticLine + "\nheld: 0; "))
        var broken = try Self.report(baseBroken: "the base does not build")
        broken.findings = nil
        #expect(MatrixRenderer.headline(broken.headline) == [
            "Base broken (B1): the base does not build; no change of outcome is counted", Self.headLine,
            Self.diagnosticLine, "held: 0; whether they execute the change: unknown",
        ])
    }

    @Test("RP-4: a bold label, the detail and the diagnostic as code; the lead capitalised")
    func markdown() throws {
        let comment = MarkdownComment.render(try Self.report())
        let head = "**Head build failed (R11 build-failed):** `Package.swift does not build`; "
            + "no change of outcome is counted\\"
        #expect(comment.contains(head + "\n`Package.swift:56:8: 'treatAllWarnings(as:_:)' is unavailable`\\\n"))
        #expect(comment.contains("Lead: head build failed, no change of outcome counted: hunk view first"))
        var plain = try Self.report()
        plain.findings = nil
        let bare = MarkdownComment.render(plain)
        #expect(bare.contains(head + "\n`Package.swift:56:8: 'treatAllWarnings(as:_:)' is unavailable`\\\nheld: 0; "))
    }

    @Test("FI-9: the head line, its diagnostic line and the lead line pass the deny list")
    func denyList() throws {
        let failure = try #require(HeadBuildFailure(Head.blockedArms()))
        let texts = [
            failure.line, failure.label, failure.diagnosticLine ?? "", Self.leadLine,
            MarkdownHeadline.headBrokenLines(failure).joined(separator: "\n"),
            MarkdownHeadline.leadLine(try #require(try Self.report().findings).lead),
        ]
        for text in texts {
            #expect(DenyList.violations(in: text).isEmpty, "\(text): \(DenyList.violations(in: text))")
        }
        #expect(failure.label == "Head build failed (R10, R11 build-failed)")
    }

    @Test("RP-5 (1.4): head_broken in the headline and the lead validates; changed is absent")
    func document() throws {
        let report = try Self.report()
        let data = try MatrixRenderer.json(report)
        #expect(try SchemaValidator.standard().errors(in: data).isEmpty)
        let json = try PRReportDocumentTests.json(data)
        let headline = try #require(json["headline"] as? [String: Any])
        #expect(headline["head_broken"] as? String == Head.detail)
        #expect(headline["changed"] == nil)
        let lead = try #require(json["lead"] as? [String: Any])
        #expect(lead["head_broken"] as? Bool == true)
        #expect(lead["base_broken"] as? Bool == false)
        var plain = report
        plain.findings = nil
        let bare = try PRReportDocumentTests.json(try MatrixRenderer.json(plain))
        #expect((bare["headline"] as? [String: Any])?["head_broken"] as? String == Head.detail)
        #expect(try SchemaValidator.standard().errors(in: try MatrixRenderer.json(plain)).isEmpty)
    }

    @Test("E100: a lead stored before 1.4 decodes with headBroken false")
    func leadDecoding() throws {
        let stored = """
            {"view":"hunks","discriminating":0,"discriminatingRules":[],"flipped":0,"flippedRules":[],"baseBroken":true}
            """
        let lead = try JSONDecoder().decode(LeadOrder.self, from: Data(stored.utf8))
        #expect(lead.baseBroken)
        #expect(!lead.headBroken)
        let current = LeadOrder(rows: [], baseBroken: false, headBroken: true)
        #expect(try JSONDecoder().decode(LeadOrder.self, from: try JSONEncoder().encode(current)) == current)
    }
}
