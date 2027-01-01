@testable import DocLint
import TDReviewCore
import Testing

@Suite("Doc-lint messages")
struct DocLinterTests {
    @Test("Resolved references give no violations")
    func resolved() {
        let text = "/// EX-1–3, SW-16a: see E1, E2 and §7.4, §A.1"
        #expect(SyntheticSpec.violations(in: text).isEmpty)
    }

    @Test("Each kind names its unknown ID on the line it is read from")
    func unknownIDs() {
        let text = "// EX-8\n// E62\n// §12.6\n"
        #expect(SyntheticSpec.violations(in: text) == [
            "Sources/Example.swift:1: unknown requirement EX-8",
            "Sources/Example.swift:2: unknown decision E62",
            "Sources/Example.swift:3: unknown section §12.6",
        ])
    }

    @Test("An unknown ID read from a range names the range")
    func unknownInRange() {
        #expect(SyntheticSpec.violations(in: "EX-2–4") == [
            "Sources/Example.swift:1: unknown requirement EX-4 (in EX-2–4)",
        ])
    }

    @Test("A suffix is a distinct ID: SW-16a and SW-16b do not define SW-16")
    func suffixIsDistinct() {
        #expect(SyntheticSpec.violations(in: "SW-16") == ["Sources/Example.swift:1: unknown requirement SW-16"])
    }

    @Test("A malformed range is reported as written")
    func malformedRange() {
        let written = "EX-3" + "–1"
        #expect(SyntheticSpec.violations(in: "\n" + written) == ["Sources/Example.swift:2: malformed range " + written])
    }

    @Test("A run lists violations by path, then line, and adds duplicate definitions")
    func runOrder() {
        let linter = DocLinter(definitions: SyntheticSpec.definitions, allowlist: [])
        let report = linter.lint([
            SourceText(path: "Tests/B.swift", text: "// EX-9\n// EX-8\n", role: .swiftSource),
            SourceText(path: "README.md", text: "§12.6", role: .projectGuide),
        ])
        #expect(report.violations.map(\.description) == [
            "README.md:1: unknown section §12.6",
            "Tests/B.swift:1: unknown requirement EX-9",
            "Tests/B.swift:2: unknown requirement EX-8",
        ])
        #expect(report.fileCount == 2)
        #expect(report.referenceCount == 3)
    }

    @Test("The summary never reads as a bill of health (FI-9)")
    func summaryWording() {
        let passing = DocLintReport(violations: [], fileCount: 3, referenceCount: 12)
        let failing = DocLintReport(
            violations: [DocLintViolation(path: "a.md", line: 1, message: "unknown requirement EX-8")],
            fileCount: 3,
            referenceCount: 12
        )
        #expect(passing.summary == "doc-lint: 12 references in 3 files resolve to their definitions")
        #expect(failing.summary == "doc-lint: 1 violation in 1 of 3 files")
        #expect(DenyList.violations(in: passing.summary).isEmpty)
        #expect(DenyList.violations(in: failing.summary).isEmpty)
    }
}
