/// What kind of file is being linted, which decides the references read from it.
///
/// `D<n>` / `E<n>` tokens are decision references only where nothing else spells them: Swift
/// sources, the project guides (the probes' READMEs among them) and the decision records. In the
/// PRD, other prose and shell scripts, `E1` or `D2` can be anything, so they are not read there.
public enum FileRole: String, CaseIterable, Hashable, Sendable {
    /// `docs/TDR PRD v1.0.md`.
    case specification
    /// `docs/classification-decisions.md`, `docs/execution-decisions.md`.
    case decisionRecord
    /// Other Markdown: the rest of `docs/*.md`.
    case document
    /// `CLAUDE.md`, `README.md` and the probes' Markdown, which records their decisions.
    case projectGuide
    /// `Package.swift` and the Swift files under `Sources`, `Tests`, `Probes` and `docs`.
    case swiftSource
    /// The probes' shell scripts (`Probes/StreamProbe/run.sh`).
    case shellScript

    /// The reference kinds checked in a file of this role.
    public var kinds: Set<ReferenceKind> {
        switch self {
        case .specification, .document, .shellScript:
            [.requirement, .section]

        case .decisionRecord, .projectGuide, .swiftSource:
            [.requirement, .section, .decision]
        }
    }

    /// Whether the file is Markdown, so its headings give the allowlist's section context.
    public var isMarkdown: Bool {
        switch self {
        case .specification, .decisionRecord, .document, .projectGuide: true
        case .swiftSource, .shellScript: false
        }
    }
}
