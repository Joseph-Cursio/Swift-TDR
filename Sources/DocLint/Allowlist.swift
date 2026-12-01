/// The references that may stay unresolved, each with its file, heading and reason.
///
/// Keep this short: an entry is for an ID the PRD's change log says was removed or split, named
/// only under that change-log heading. Anything else is fixed at the reference. An entry that
/// matches nothing is itself a violation, so a fixed reference takes its entry with it. An
/// entry's own declaration here names its ID without using it.
public enum Allowlist {
    /// The repository's entries.
    public static let entries: [AllowlistEntry] = [
        AllowlistEntry(
            file: "docs/TDR PRD v1.0.md",
            id: "FR-28",
            heading: "## Revision notes (v0.1 → v0.2)",
            reason: "v0.2's change log records that FR-28 (and force_run) were removed"
        ),
        AllowlistEntry(
            file: "docs/TDR PRD v1.0.md",
            id: "UC-5",
            heading: "## Revision notes (v0.3.1 → v0.4)",
            reason: "v0.4's change log records that UC-5 was split into UC-5a–d"
        ),
    ]
}
