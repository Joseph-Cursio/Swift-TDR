import RevidCore

/// The Swift profile's `assertions_equivalent` (§11.1): compares two versions of one
/// test by their extracted facts, following docs/classification-decisions.md D12–D13.
///
/// Order of questions (CL-3), after D12's binding pairing has rewritten the local
/// placeholders of both sides (``LocalBindingPairing``):
/// 1. Syntax errors on either side → assertive / `unknown` (D12).
/// 2. Assertion directions (D12) and SW-16a weakening (`try?`, early returns). Any
///    direction → assertive, with the combined direction.
/// 3. Literal inputs or `arguments:` text differ → input (D13, D8).
/// 4. Otherwise structural.
///
/// Reasons come in a fixed order: paired assertions in source order, unpaired removed,
/// unpaired added, `try?`, early returns; then input reasons.
public struct SwiftBodyComparator: BodyComparator {
    /// Creates the comparator; it holds no state.
    public init() {
        // Stateless: every comparison reads only the two entries it is given.
    }

    /// CL-3, D12, D13: structural, assertive (with direction) or input. E106: a test that folds
    /// assertion helpers is compared by its composite body (``InventoryEntry/comparedBody``).
    public func compare(base: InventoryEntry, head: InventoryEntry) -> BodyComparison {
        if base.comparedBody.hasSyntaxErrors || head.comparedBody.hasSyntaxErrors {
            return BodyComparison(kind: .assertive, direction: .unknown, reasons: ["syntax errors"])
        }
        let (baseBody, headBody) = Self.pairingLocals(base: base.comparedBody, head: head.comparedBody)
        let findings = Self.assertionFindings(base: baseBody.assertions, head: headBody.assertions)
            + Self.weakeningFindings(base: baseBody, head: headBody)
        if let direction = Self.combine(findings.map(\.direction)) {
            return BodyComparison(kind: .assertive, direction: direction, reasons: Self.unique(findings.map(\.reason)))
        }
        var inputReasons: [String] = []
        if baseBody.inputLiterals != headBody.inputLiterals {
            inputReasons.append("literal input changed")
        }
        if base.arguments?.text != head.arguments?.text {
            inputReasons.append("arguments changed")
        }
        if !inputReasons.isEmpty {
            return BodyComparison(kind: .input, direction: nil, reasons: inputReasons)
        }
        return BodyComparison(kind: .structural, direction: nil, reasons: [])
    }

    /// D12 binding pairing: both bodies with every local placeholder in subjects, expected
    /// values and input literals rewritten under one pairing of their bindings, and unpaired
    /// literal locals in comparison operands read as expected values.
    static func pairingLocals(base: BodyFacts, head: BodyFacts) -> (BodyFacts, BodyFacts) {
        guard !base.bindings.isEmpty || !head.bindings.isEmpty else {
            return (base, head)
        }
        let pairing = LocalBindingPairing(base: base.bindings, head: head.bindings)
        var rewrittenBase = base
        var rewrittenHead = head
        rewrittenBase.assertions = base.assertions.map { pairing.rewrite($0, side: .base) }
        rewrittenBase.inputLiterals = pairing.rewriteInputs(base.inputLiterals, side: .base)
        rewrittenHead.assertions = head.assertions.map { pairing.rewrite($0, side: .head) }
        rewrittenHead.inputLiterals = pairing.rewriteInputs(head.inputLiterals, side: .head)
        return (rewrittenBase, rewrittenHead)
    }

    /// D12: assertions compared as multisets of signatures. Matching signatures cancel;
    /// what is left is paired in source order, and the surplus is removed (looser) or
    /// added (stricter).
    static func assertionFindings(base: [AssertionFact], head: [AssertionFact]) -> [DirectionFinding] {
        var unmatchedHead = Array(head.indices)
        var removed: [AssertionFact] = []
        for fact in base {
            let signature = AssertionSignature(fact)
            if let position = unmatchedHead.firstIndex(where: { AssertionSignature(head[$0]) == signature }) {
                unmatchedHead.remove(at: position)
            } else {
                removed.append(fact)
            }
        }
        let added = unmatchedHead.map { head[$0] }
        let pairCount = min(removed.count, added.count)
        var findings: [DirectionFinding] = []
        for index in 0..<pairCount {
            findings += AssertionPairComparison.compare(removed[index], added[index])
        }
        findings += removed.dropFirst(pairCount).map(AssertionPairComparison.removed)
        findings += added.dropFirst(pairCount).map(AssertionPairComparison.added)
        return findings
    }

    /// SW-16a, D12: more `try?` outside assertions, or more early returns before the last
    /// assertion, is looser; fewer is stricter.
    static func weakeningFindings(base: BodyFacts, head: BodyFacts) -> [DirectionFinding] {
        var findings: [DirectionFinding] = []
        if head.tryOptionalCount > base.tryOptionalCount {
            findings.append(DirectionFinding(direction: .looser, reason: "new try?"))
        } else if head.tryOptionalCount < base.tryOptionalCount {
            findings.append(DirectionFinding(direction: .stricter, reason: "try? removed"))
        }
        if head.earlyExitCount > base.earlyExitCount {
            findings.append(DirectionFinding(direction: .looser, reason: "new early return"))
        } else if head.earlyExitCount < base.earlyExitCount {
            findings.append(DirectionFinding(direction: .stricter, reason: "early return removed"))
        }
        return findings
    }

    /// D12: none → `nil` (equivalent); any `unknown` → `unknown`; only looser → `looser`;
    /// only stricter → `stricter`; any `changed`, or looser with stricter → `changed`.
    static func combine(_ directions: [AssertionDirection]) -> AssertionDirection? {
        let present = Set(directions).subtracting([.equivalent])
        if present.isEmpty {
            return nil
        }
        if present.contains(.unknown) {
            return .unknown
        }
        if present == [.looser] {
            return .looser
        }
        if present == [.stricter] {
            return .stricter
        }
        return .changed
    }

    private static func unique(_ reasons: [String]) -> [String] {
        var seen: Set<String> = []
        return reasons.filter { seen.insert($0).inserted }
    }
}
