import TDReviewCore

/// One direction the comparator found, with the reason shown in reports (CL-3).
struct DirectionFinding: Hashable {
    var direction: AssertionDirection
    var reason: String
    /// E139: an assertion TD-Review read went, and this call stands where it was: the check may be in that function
    /// now.
    var movedInto: String?
}

/// D12: compares one removed assertion with the added assertion paired with it, and
/// describes unpaired ones.
enum AssertionPairComparison {
    /// The relation the profile gives unrecognised assertion-like calls (D12).
    static let opaqueRelation = "opaque"
    /// E139: a call of a test-code function that holds an assertion.
    static let helperCallRelation = "helper-call"

    /// Whether only the text of `fact` says what it checks.
    static func isUnread(_ fact: AssertionFact) -> Bool {
        fact.relation == opaqueRelation || fact.relation == helperCallRelation
    }

    /// D12: `==` → `<=`/`>=`, `<` → `<=` and `>` → `>=` are looser; the reverses stricter.
    private static let looserRelations: Set<[String]> = [["==", "<="], ["==", ">="], ["<", "<="], [">", ">="]]

    /// The directions one pair yields, in a fixed order: strength, relation, expected values
    /// (or, with no expected value, the subject: D12), tolerance, condition depth, swallowed. A
    /// pair involving an opaque assertion is `unknown`.
    static func compare(_ baseAssertion: ComparedAssertion, _ headAssertion: ComparedAssertion) -> [DirectionFinding] {
        let (base, head) = (baseAssertion.fact, headAssertion.fact)
        if isUnread(base) || isUnread(head) {
            let kinds = base.kind == head.kind ? base.kind : "\(base.kind) → \(head.kind)"
            var finding = DirectionFinding(direction: .unknown, reason: "opaque assertion changed: \(kinds)")
            finding.movedInto = isUnread(base) ? nil : head.kind
            return [finding]
        }
        var findings: [DirectionFinding] = []
        if base.strength != head.strength {
            let direction: AssertionDirection = base.strength == .require ? .looser : .stricter
            findings.append(DirectionFinding(direction: direction, reason: "\(base.kind) → \(head.kind)"))
        }
        if base.relation != head.relation {
            findings.append(DirectionFinding(
                direction: relationDirection(from: base.relation, to: head.relation),
                reason: "\(base.relation) → \(head.relation)"
            ))
        }
        if base.expected != head.expected {
            findings.append(DirectionFinding(
                direction: .changed,
                reason: "expected \(list(base.expected)) → \(list(head.expected))"
            ))
        } else if base.expected.isEmpty, base.subject != head.subject {
            // D12: with no expected literal the subject is the oracle (locals already rewritten by
            // binding pairing).
            findings.append(DirectionFinding(direction: .changed, reason: "condition changed"))
        } else if baseAssertion.repointed != headAssertion.repointed {
            findings.append(DirectionFinding(direction: .changed, reason: "compared local has another value"))
        }
        if let direction = toleranceDirection(from: base.tolerance, to: head.tolerance) {
            findings.append(DirectionFinding(
                direction: direction,
                reason: "accuracy \(base.tolerance ?? "none") → \(head.tolerance ?? "none")"
            ))
        }
        if let finding = conditionFinding(from: base.conditionDepth, to: head.conditionDepth) {
            findings.append(finding)
        }
        if base.isSwallowed != head.isSwallowed {
            findings.append(head.isSwallowed
                ? DirectionFinding(direction: .looser, reason: "assertion now in swallowing catch")
                : DirectionFinding(direction: .stricter, reason: "assertion no longer in swallowing catch"))
        }
        if base.isInKnownIssue != head.isInKnownIssue {
            findings.append(head.isInKnownIssue
                ? DirectionFinding(direction: .looser, reason: "assertion now in withKnownIssue")
                : DirectionFinding(direction: .stricter, reason: "assertion no longer in withKnownIssue"))
        }
        return findings
    }

    /// D12: an unpaired removed assertion is looser.
    static func removed(_ fact: AssertionFact) -> DirectionFinding {
        DirectionFinding(direction: .looser, reason: "assertion removed: \(describe(fact))")
    }

    /// D12: an unpaired added assertion is stricter. An added call of a function that holds one gives no finding
    /// (E139): TD-Review doesn't read what it checks, and `stricter` could make an edit beside it read as harmless.
    static func added(_ fact: AssertionFact) -> DirectionFinding? {
        guard fact.relation != helperCallRelation else {
            return nil
        }
        return DirectionFinding(direction: .stricter, reason: "assertion added: \(describe(fact))")
    }

    /// `#expect ==`, `#require`, `XCTAssertEqual`, `assertSnapshot`.
    static func describe(_ fact: AssertionFact) -> String {
        guard fact.kind.hasPrefix("#"), fact.relation != "truth", fact.relation != opaqueRelation else {
            return fact.kind
        }
        return "\(fact.kind) \(fact.relation)"
    }

    /// D12: conditions are counted: a deeper assertion is looser, a shallower one stricter.
    private static func conditionFinding(from base: Int, to head: Int) -> DirectionFinding? {
        if base == head {
            return nil
        }
        if base == 0 {
            return DirectionFinding(direction: .looser, reason: "assertion now conditional")
        }
        if head == 0 {
            return DirectionFinding(direction: .stricter, reason: "assertion no longer conditional")
        }
        return head > base
            ? DirectionFinding(direction: .looser, reason: "assertion under more conditions (\(base) → \(head))")
            : DirectionFinding(direction: .stricter, reason: "assertion under fewer conditions (\(base) → \(head))")
    }

    private static func relationDirection(from base: String, to head: String) -> AssertionDirection {
        if looserRelations.contains([base, head]) {
            return .looser
        }
        if looserRelations.contains([head, base]) {
            return .stricter
        }
        return .changed
    }

    /// D12: a larger numeric tolerance is looser, a smaller one stricter; adding one to an
    /// exact comparison is looser. Anything non-numeric is `changed`; the same value spelled
    /// differently (`0.01`, `1e-2`) is no change (`nil`).
    private static func toleranceDirection(from base: String?, to head: String?) -> AssertionDirection? {
        guard base != head else {
            return nil
        }
        switch (base.map(numericValue), head.map(numericValue)) {
        case (nil, .some(.some)):
            return .looser

        case (.some(.some), nil):
            return .stricter

        case let (.some(.some(old)), .some(.some(new))):
            if new == old {
                return nil
            }
            return new > old ? .looser : .stricter

        default:
            return .changed
        }
    }

    private static func numericValue(_ text: String) -> Double? {
        Double(text.filter { $0 != " " && $0 != "_" })
    }

    private static func list(_ values: [String]) -> String {
        values.isEmpty ? "none" : values.map(SpelledValue.of).joined(separator: ", ")
    }
}
