import TDReviewCore

/// The Swift profile's `assertions_equivalent` (§11.1): compares two versions of one
/// test by their extracted facts, following docs/classification-decisions.md D12–D13.
///
/// Order of questions (CL-3), after D12's binding pairing has rewritten the local
/// placeholders of both sides (``LocalBindingPairing``):
/// 1. Syntax errors on either side → assertive / `unknown` (D12).
/// 2. Assertion directions (D12) and SW-16a weakening (`try?`, early returns). Any
///    direction → assertive, with the combined direction; `stricter` is `changed` when an input was swapped (E148).
/// 3. Literal inputs or `arguments:` text differ → input (D13, D8).
/// 4. Otherwise structural.
///
/// Reasons come in a fixed order: paired assertions in source order, unpaired removed,
/// unpaired added, `try?`, early returns; then input reasons.
public struct SwiftBodyComparator: BodyComparator {
    /// D12: what the package declares, read only when a comparison depends on it.
    let declarations: PackageDeclarations?

    /// Compares by the two entries alone: a local whose initializer calls another function may be one whose
    /// helper was renamed, so it reads structural (D12).
    public init() {
        declarations = nil
    }

    /// Also tells a renamed helper from another function, by what the package declares (D12): `base` and `head` are
    /// its Swift files at each revision, placed by SwiftPM's convention.
    public init(base: [SourceFile], head: [SourceFile]) {
        func placed(_ files: [SourceFile]) -> [PackageDeclarations.File] {
            files.map { file in
                let place = SwiftPackageLayout.conventional.classify(file.path).pathClass
                return PackageDeclarations.File(source: file, isTestCode: place != .production)
            }
        }
        let files = (base: placed(base), head: placed(head))
        declarations = PackageDeclarations { files }
    }

    init(declarations: PackageDeclarations) {
        self.declarations = declarations
    }

    /// CL-3, D12, D13: structural, assertive (with direction) or input. E106: a test that folds
    /// assertion helpers is compared by its composite body (``InventoryEntry/comparedBody``).
    public func compare(base: InventoryEntry, head: InventoryEntry) -> BodyComparison {
        if base.comparedBody.hasSyntaxErrors || head.comparedBody.hasSyntaxErrors {
            return BodyComparison(kind: .assertive, direction: .unknown, reasons: ["syntax errors"])
        }
        let (baseBody, headBody) = (base.comparedBody, head.comparedBody)
        let pairing = LocalBindingPairing(
            base: baseBody.bindings,
            head: headBody.bindings,
            literalReads: (baseBody.literalReads, headBody.literalReads),
            declarations: declarations
        )
        let names = RenamedFunctions(base: base, head: head)
        let assertionFindings = Self.assertionFindings(
            base: baseBody.assertions.map { pairing.compared($0, side: .base) },
            head: headBody.assertions.map { pairing.compared(names.restored($0), side: .head) }
        )
        let findings = assertionFindings.map(names.named) + Self.weakeningFindings(base: baseBody, head: headBody)
        if let direction = Self.combine(findings.map(\.direction)) {
            var comparison = BodyComparison(
                kind: .assertive, direction: direction, reasons: Self.unique(findings.map(\.reason))
            )
            if direction == .stricter, SwappedInputs(base: base, head: head, pairing: pairing).found {
                comparison.direction = .changed
                comparison.reasons.append("literal input changed")
            }
            comparison.movedInto = Self.unique(findings.compactMap(\.movedInto))
            return comparison
        }
        var inputReasons: [String] = []
        if pairing.changesLiteralReads || pairing.rewriteInputs(baseBody.inputLiterals, side: .base)
            != pairing.rewriteInputs(headBody.inputLiterals, side: .head) {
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

    public func isRenamedType(from old: String, to new: String) -> Bool {
        declarations?.isRenamedType(from: old, to: new) ?? false
    }

    public func spelled(_ value: String) -> String {
        SpelledValue.of(value)
    }

    /// D12: assertions compared as multisets of signatures. Matching signatures cancel, then
    /// those that read alike (``AssertionSignature/readAlike(_:_:)``); what is left is paired in
    /// source order, and the surplus is removed (looser) or added (stricter).
    static func assertionFindings(base: [ComparedAssertion], head: [ComparedAssertion]) -> [DirectionFinding] {
        var unmatchedHead = Array(head.indices)
        var removed: [ComparedAssertion] = []
        for fact in base {
            let signature = AssertionSignature(fact)
            if let position = unmatchedHead.firstIndex(where: { AssertionSignature(head[$0]) == signature }) {
                unmatchedHead.remove(at: position)
            } else {
                removed.append(fact)
            }
        }
        removed.removeAll { fact in
            let position = unmatchedHead.firstIndex { AssertionSignature.readAlike(fact, head[$0]) }
            return position.map { unmatchedHead.remove(at: $0) } != nil
        }
        let added = unmatchedHead.map { head[$0] }
        let pairCount = min(removed.count, added.count)
        var findings: [DirectionFinding] = []
        for index in 0..<pairCount {
            findings += AssertionPairComparison.compare(removed[index], added[index])
        }
        findings += removed.dropFirst(pairCount).map(\.fact).map(AssertionPairComparison.removed)
        findings += added.dropFirst(pairCount).map(\.fact).compactMap(AssertionPairComparison.added)
        return findings
    }

    /// SW-16a, D12: more `try?` outside assertions, or more early returns before the last
    /// assertion, is looser; fewer is stricter. With calls of asserting helpers counted as assertions (E139), more is
    /// looser too, but fewer says nothing, as an added call doesn't.
    static func weakeningFindings(base: BodyFacts, head: BodyFacts) -> [DirectionFinding] {
        var findings: [DirectionFinding] = []
        if head.tryOptionalCount > base.tryOptionalCount {
            findings.append(DirectionFinding(direction: .looser, reason: "new try?"))
        } else if head.tryOptionalCount < base.tryOptionalCount {
            findings.append(DirectionFinding(direction: .stricter, reason: "try? removed"))
        }
        if head.earlyExitCount > base.earlyExitCount || head.earlyExitsBeforeCalls > base.earlyExitsBeforeCalls {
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
