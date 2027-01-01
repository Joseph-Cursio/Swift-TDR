import TDReviewCore

/// D12 (#119): whether two comparisons with an expected literal check the same thing. Their subjects are no part of the
/// signature (``AssertionSignature``), so that a renamed local or an extracted one reads the same, and this asks the
/// rest: another function, member, property or variable, when both it and the old one are there at both revisions.
///
/// A class, as a test with many assertions asks for the names of the same few locals again and again.
final class SubjectComparison {
    private let pairing: LocalBindingPairing
    private let declarations: PackageDeclarations?
    private lazy var baseLocals = CalledNames.all(in: pairing.base)
    private lazy var headLocals = CalledNames.all(in: pairing.head)
    /// What each subject names, by its definition.
    private var baseNames: [String: CalledNames] = [:]
    private var headNames: [String: CalledNames] = [:]

    init(pairing: LocalBindingPairing, declarations: PackageDeclarations?) {
        self.pairing = pairing
        self.declarations = declarations
    }

    func finding(_ base: ComparedAssertion, _ head: ComparedAssertion) -> DirectionFinding? {
        // A re-pointed or split local is found by the signature.
        guard !AssertionSignature.subjectIsOracle(base.fact), !AssertionSignature.subjectIsOracle(head.fact),
              base.repointed == head.repointed, base.fact.subject != head.fact.subject,
              let replaced = pairing.variableReplacement(from: base.fact.subject, to: head.fact.subject)
                ?? replacedNames(base, head) else {
            return nil
        }
        return DirectionFinding(direction: .changed, reason: Self.reason(replaced))
    }

    /// Whether the two check one thing, as far as the names in their subjects tell.
    func isSameCheck(_ base: ComparedAssertion, _ head: ComparedAssertion) -> Bool {
        if base.fact.subject == head.fact.subject {
            return !base.fact.subject.isEmpty
        }
        guard declarations != nil, !AssertionSignature.subjectIsOracle(base.fact),
              !AssertionSignature.subjectIsOracle(head.fact) else {
            return false
        }
        let old = names(of: base, side: .base)
        return !old.uses.isEmpty && old.uses == names(of: head, side: .head).uses && finding(base, head) == nil
    }

    /// A value computed through several locals can name many things, which would say little.
    private static func reason(_ replaced: NameReplacement) -> String {
        let mostNames = 2
        guard max(replaced.old.count, replaced.new.count) <= mostNames else {
            return "compared value comes from other code"
        }
        let (old, new) = (replaced.old.joined(separator: ", "), replaced.new.joined(separator: ", "))
        return "compared value uses \(new) instead of \(old)"
    }

    private func replacedNames(_ base: ComparedAssertion, _ head: ComparedAssertion) -> NameReplacement? {
        declarations.flatMap { declarations in
            pairing.replacement(
                of: names(of: base, side: .base), by: names(of: head, side: .head), declarations: declarations
            )
        }
    }

    private func names(of assertion: ComparedAssertion, side: LocalBindingPairing.Side) -> CalledNames {
        if let known = side == .base ? baseNames[assertion.definition] : headNames[assertion.definition] {
            return known
        }
        let names = CalledNames.of(assertion.definition, locals: side == .base ? baseLocals : headLocals)
        if side == .base {
            baseNames[assertion.definition] = names
        } else {
            headNames[assertion.definition] = names
        }
        return names
    }
}
