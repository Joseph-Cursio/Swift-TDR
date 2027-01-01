/// One setting of FI-5's enumeration: a class variant, a tier, a capability profile, B1 and the
/// randomised flag. Every read cell in the tier then ranges over ``EnumerationSpace/atoms``.
struct EnumerationSetting: Sendable {
    var variant: EnumerationSpace.ClassVariant
    var tier: Tier
    var profile: FrameworkCapabilities
    var baseBroken: Bool
    var randomised: Bool
    /// R11 has a known issue that R01's run doesn't show (E127); only the tuples where it can.
    var newKnownIssue = false

    /// The classes whose R01 and R11 run one test text.
    private static let newKnownIssueClasses: Set<ChangeClass> = [.new, .modifiedAssertive, .supportAffected]

    static var all: [Self] {
        crossed + crossed.compactMap { setting in
            guard setting.variant.full, newKnownIssueClasses.contains(setting.variant.changeClass) else {
                return nil
            }
            var copy = setting
            copy.newKnownIssue = true
            return copy
        }
    }

    private static var crossed: [Self] {
        EnumerationSpace.classes.flatMap { variant in
            Tier.allCases.flatMap { tier in
                EnumerationSpace.profiles.flatMap { profile in
                    [false, true].flatMap { broken in
                        (variant.changeClass == .supportAffected ? [false, true] : [false]).map { randomised in
                            Self(
                                variant: variant, tier: tier, profile: profile, baseBroken: broken,
                                randomised: randomised
                            )
                        }
                    }
                }
            }
        }
    }

    /// The setting the rule document's unnamed families are read from.
    var isReference: Bool {
        tier == .two && profile.framework == "full" && !baseBroken && !randomised && !newKnownIssue
    }

    var context: FindingsContext {
        var built = FindingsContext(
            tier: tier, arms: [], capabilities: [profile], baseBroken: baseBroken ? "enumerated" : nil
        )
        built.linkage = LinkageReport(state: .built)
        return built
    }

    /// The tuples the setting ranges over.
    var tuples: [[Arm: Outcome]] {
        guard newKnownIssue else {
            return combinations
        }
        return combinations.filter { tuple in
            guard tuple[.r11] == .xfail, let old = tuple[.r01] else {
                return false
            }
            return old == .xfail || old.group == .red || old == .dncUnit
        }
    }

    /// The in-tier read cells' tuples: every combination, or the all-P tuple alone.
    private var combinations: [[Arm: Outcome]] {
        let arms = ClassReads.readSet(variant.changeClass).filter(tier.arms.contains)
        guard variant.full else {
            return [Dictionary(uniqueKeysWithValues: arms.map { ($0, Outcome.pass) })]
        }
        return arms.reduce(into: [[:]]) { partial, arm in
            partial = partial.flatMap { tuple in
                EnumerationSpace.atoms.map { atom in tuple.merging([arm: atom]) { _, new in new } }
            }
        }
    }

    func row(_ tuple: [Arm: Outcome]) -> MatrixRow {
        let changeClass = variant.changeClass
        let key = TestKey(module: "M", suitePath: [], name: "t()")
        var row = MatrixRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: [.dropped, .silenced].contains(changeClass) ? nil : key,
            changeClass: changeClass,
            framework: profile.framework,
            file: "T.swift",
            cells: Arm.allCases.map { ArmCell(arm: $0, cell: cell(tuple[$0] ?? .notMeaningful, in: $0)) },
            facts: RowFacts(direction: variant.direction, flags: randomised ? [.randomisedInputs] : [])
        )
        row.changesOutcome = MatrixBuilder.changesOutcome(row, tier: tier)
        return row
    }

    /// A cell with `outcome`; where R11 has a known issue of its own, with the known issues of its run.
    private func cell(_ outcome: Outcome, in arm: Arm) -> CellResult {
        guard newKnownIssue, outcome == .xfail || outcome.group == .red else {
            return CellResult(outcome: outcome)
        }
        let lines = arm == .r11 ? [1, 2] : [1]
        let locations = lines.map { IssueLocation(path: "T.swift", line: $0) }
        return CellResult(outcome: outcome, knownIssues: KnownIssueRecord(happened: locations))
    }

    func describe(_ tuple: [Arm: Outcome]) -> String {
        let cells = tuple.keys.sorted().map { "\($0.rawValue) \(tuple[$0]?.label ?? "·")" }.joined(separator: " ")
        let direction = variant.direction.map { " (\($0.rawValue))" } ?? ""
        return "\(variant.changeClass.rawValue)\(direction) \(cells) · tier \(tier.rawValue) · \(profile.framework)"
            + (baseBroken ? " · B1" : "") + (randomised ? " · randomised" : "")
            + (newKnownIssue ? " · new known issue" : "")
    }
}
