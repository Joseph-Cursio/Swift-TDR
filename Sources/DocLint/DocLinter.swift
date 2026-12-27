import Foundation

/// The M0 doc-lint (PRD reading guide): every requirement, decision and section reference in the
/// repository resolves to a definition, and no ID is defined twice. Linting a repository also runs
/// `GoldenQuoteLinter` over the PRD.
///
/// Bare rule IDs (`U1`, `X1r`) and arm IDs (`R00`) are not read: `M1` is also a milestone, and
/// `RuleTableValidator` already checks the rule table against itself.
public struct DocLinter: Sendable {
    /// What references resolve against.
    public let definitions: Definitions
    /// References that may stay unresolved.
    public let allowlist: [AllowlistEntry]

    /// Creates a linter over parsed definitions.
    public init(definitions: Definitions, allowlist: [AllowlistEntry] = Allowlist.entries) {
        self.definitions = definitions
        self.allowlist = allowlist
    }

    /// Checks one file's references.
    public func check(_ source: SourceText) -> FileCheck {
        let scan = ReferenceScanner(kinds: source.role.kinds).scan(source.text)
        let lines = LineIndex(text: source.text, markdown: source.role.isMarkdown)
        var violations: [DocLintViolation] = []
        var used: Set<AllowlistEntry> = []
        for reference in scan.references where !definitions.defines(reference.id, kind: reference.kind) {
            if allowlist.contains(where: { $0.isDeclaration(of: reference.id, in: source.path) }) { continue }
            let line = lines.line(at: reference.offset)
            let heading = lines.heading(above: line)
            let covering = allowlist.first { $0.covers(id: reference.id, file: source.path, heading: heading) }
            if let entry = covering {
                used.insert(entry)
                continue
            }
            let range = reference.written == reference.id ? "" : " (in \(reference.written))"
            violations.append(DocLintViolation(
                path: source.path,
                line: line,
                message: "unknown \(reference.kind.rawValue) \(reference.id)\(range)"
            ))
        }
        for malformed in scan.malformed {
            violations.append(DocLintViolation(
                path: source.path,
                line: lines.line(at: malformed.offset),
                message: "malformed range \(malformed.written)"
            ))
        }
        return FileCheck(violations: violations.sorted(), referenceCount: scan.references.count, usedEntries: used)
    }

    /// Checks `files`, adding the definitions' duplicates and the allowlist entries nothing used.
    public func lint(_ files: [SourceText]) -> DocLintReport {
        var violations = definitions.duplicateViolations()
        var references = 0
        var used: Set<AllowlistEntry> = []
        for file in files {
            let check = check(file)
            violations += check.violations
            references += check.referenceCount
            used.formUnion(check.usedEntries)
        }
        for entry in allowlist where !used.contains(entry) {
            violations.append(DocLintViolation(
                path: "Sources/" + entry.declaredIn,
                line: entry.declaredAt,
                message: "allowlist entry for \(entry.id) in \(entry.file) matches no reference"
            ))
        }
        return DocLintReport(violations: violations.sorted(), fileCount: files.count, referenceCount: references)
    }

    /// Reads the definitions and every linted file under `root`, and lints them.
    public static func lint(root: URL, allowlist: [AllowlistEntry] = Allowlist.entries) throws -> DocLintReport {
        let files = RepositoryLayout.files(under: root)
        var sources: [SourceText] = []
        var unreadable: [DocLintViolation] = []
        for file in files {
            if let text = try? String(contentsOf: root.appendingPathComponent(file.path), encoding: .utf8) {
                sources.append(SourceText(path: file.path, text: text, role: file.role))
            } else {
                unreadable.append(DocLintViolation(path: file.path, line: 1, message: "not readable as UTF-8"))
            }
        }
        func source(_ path: String) throws -> SourceText {
            guard let found = sources.first(where: { $0.path == path }) else {
                throw DocLintError.missingDefinitions(path: path)
            }
            return found
        }
        let parsed = try Definitions.parse(
            specification: source(RepositoryLayout.specification),
            decisionRecords: [
                DecisionRecord(source: source(RepositoryLayout.classificationDecisions), letter: "D"),
                DecisionRecord(source: source(RepositoryLayout.executionDecisions), letter: "E"),
            ]
        )
        let report = Self(definitions: parsed, allowlist: allowlist).lint(sources)
        let goldenFile = root.appendingPathComponent(RepositoryLayout.m1Golden)
        let goldenText = try? String(contentsOf: goldenFile, encoding: .utf8)
        let quotes = try GoldenQuoteLinter(specification: source(RepositoryLayout.specification), m1Golden: goldenText)
        return DocLintReport(
            violations: (report.violations + unreadable + quotes.violations()).sorted(),
            fileCount: files.count,
            referenceCount: report.referenceCount,
            quoteCount: quotes.quotes().count
        )
    }
}
