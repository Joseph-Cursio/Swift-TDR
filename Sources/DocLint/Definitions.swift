/// Every ID a reference can resolve to, keyed as the reference spells it.
public struct Definitions: Sendable {
    /// Requirement IDs from the PRD (`SW-16a`).
    public var requirements: [String: DefinitionSite]
    /// Decision IDs from the decision records (`D19`, `E62`).
    public var decisions: [String: DefinitionSite]
    /// Numbered PRD sections, with the `§` (`§12.6`, `§A.1`).
    public var sections: [String: DefinitionSite]

    /// Creates a set of definitions.
    public init(
        requirements: [String: DefinitionSite] = [:],
        decisions: [String: DefinitionSite] = [:],
        sections: [String: DefinitionSite] = [:]
    ) {
        self.requirements = requirements
        self.decisions = decisions
        self.sections = sections
    }

    /// Reads the PRD's requirements and sections and each decision record's decisions.
    public static func parse(specification: SourceText, decisionRecords: [DecisionRecord]) -> Self {
        var merged: [String: DefinitionSite] = [:]
        for record in decisionRecords {
            let found = DefinitionParser.decisions(in: record.source, letter: record.letter)
            merged.merge(found) { first, second in
                DefinitionSite(path: first.path, lines: first.lines + second.lines)
            }
        }
        return Self(
            requirements: DefinitionParser.requirements(in: specification),
            decisions: merged,
            sections: DefinitionParser.sections(in: specification)
        )
    }

    /// Whether `id` of `kind` is defined.
    public func defines(_ id: String, kind: ReferenceKind) -> Bool {
        switch kind {
        case .requirement: requirements[id] != nil
        case .decision: decisions[id] != nil
        case .section: sections[id] != nil
        }
    }

    /// One violation per ID defined more than once, at its second definition.
    public func duplicateViolations() -> [DocLintViolation] {
        [requirements, decisions, sections].flatMap { table in
            table.compactMap { id, site -> DocLintViolation? in
                guard site.lines.count > 1 else { return nil }
                let times = site.lines.count == 2 ? "twice" : "\(site.lines.count) times"
                let lines = site.lines.map(String.init).joined(separator: ", ")
                return DocLintViolation(
                    path: site.path,
                    line: site.lines[1],
                    message: "\(id) is defined \(times) (lines \(lines))"
                )
            }
        }
        .sorted()
    }
}
