/// One setting of FI-5's enumeration: a class variant, a tier, a capability profile, B1 and the
/// randomised flag. Every read cell in the tier then ranges over ``EnumerationSpace/atoms``.
struct EnumerationSetting: Sendable {
    var variant: EnumerationSpace.ClassVariant
    var tier: Tier
    var profile: FrameworkCapabilities
    var baseBroken: Bool
    var randomised: Bool

    static var all: [Self] {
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
        tier == .two && profile.framework == "full" && !baseBroken && !randomised
    }

    var context: FindingsContext {
        var built = FindingsContext(
            tier: tier, arms: [], capabilities: [profile], baseBroken: baseBroken ? "enumerated" : nil
        )
        built.linkage = LinkageReport(state: .built)
        return built
    }

    /// The in-tier read cells' tuples: every combination, or the all-P tuple alone.
    var tuples: [[Arm: Outcome]] {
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
            cells: Arm.allCases.map { ArmCell(arm: $0, cell: CellResult(outcome: tuple[$0] ?? .notMeaningful)) },
            facts: RowFacts(direction: variant.direction, flags: randomised ? [.randomisedInputs] : [])
        )
        row.changesOutcome = MatrixBuilder.changesOutcome(row, tier: tier)
        return row
    }

    func describe(_ tuple: [Arm: Outcome]) -> String {
        let cells = tuple.keys.sorted().map { "\($0.rawValue) \(tuple[$0]?.label ?? "·")" }.joined(separator: " ")
        let direction = variant.direction.map { " (\($0.rawValue))" } ?? ""
        return "\(variant.changeClass.rawValue)\(direction) \(cells) · tier \(tier.rawValue) · \(profile.framework)"
            + (baseBroken ? " · B1" : "") + (randomised ? " · randomised" : "")
    }
}
