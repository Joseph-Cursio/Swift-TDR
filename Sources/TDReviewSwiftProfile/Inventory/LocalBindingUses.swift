import SwiftSyntax
import TDReviewCore

/// D12, D13: how the assertions of one body use its locals, to decide which initializer
/// literals read as expected values (``LocalBindingFact/expectedLiteralInputs``).
struct LocalBindingUses {
    /// For each binding id that is a whole comparison operand or a whole tolerance of an
    /// assertion, how many of its value mutations come before each such use.
    private var wholeOperandUses: [Int: Set<Int>] = [:]
    /// How many times each binding id is the whole subject of a truth assertion.
    private var wholeTruthSubjectUses: [Int: Int] = [:]
    /// How many uses of each binding id sit inside an assertion message (they do not count).
    private var messageUses: [Int: Int] = [:]
    /// The tokens of those uses.
    private(set) var messageTokens: Set<SyntaxIdentifier> = []
    /// The tokens of the uses that read no input: those, and the whole operands and tolerances.
    private var otherTokens: Set<SyntaxIdentifier> = []

    /// Records the uses of locals in one recognised assertion.
    mutating func record(_ recognised: RecognisedAssertion, locals: LocalBindingTable) {
        for token in recognised.wholeOperandReferences + [recognised.wholeToleranceReference].compactMap(\.self) {
            if let (id, mutations) = locals.useState(of: token) {
                wholeOperandUses[id, default: []].insert(mutations)
                otherTokens.insert(token.id)
            }
        }
        if let token = recognised.wholeTruthSubjectReference, let id = locals.bindingID(forUse: token) {
            wholeTruthSubjectUses[id, default: 0] += 1
        }
        for root in recognised.messageRoots {
            for token in root.tokens(viewMode: .sourceAccurate) {
                if let id = locals.bindingID(forUse: token) {
                    messageUses[id, default: 0] += 1
                    messageTokens.insert(token.id)
                    otherTokens.insert(token.id)
                }
            }
        }
    }

    /// D13: ``BodyFacts/literalReads``.
    func literalReads(locals: LocalBindingTable) -> [Int] {
        locals.literalInitializers().keys
            .flatMap { id in locals.useTokens(ofID: id).map { (id: id, token: $0) } }
            .filter { !otherTokens.contains($0.token.id) }
            .sorted { $0.token.position < $1.token.position }
            .map(\.id)
    }

    /// The bindings of `locals`. D12: a literal binding read as an expected value at some use (a
    /// whole comparison operand or tolerance) carries the indexes of its initializer's input
    /// literals; a mutated binding, those of the literal value it has at each such use (its
    /// initializer, or an unconditional plain assignment of a literal); a comparison binding read
    /// as its comparison at some use (the whole subject of a truth assertion) carries those of its
    /// expected operands (under `false` the comparison is a subject, and its literals stay
    /// inputs). Promotion is decided per use, so another use elsewhere changes nothing. Uses
    /// inside assertion messages do not count.
    func facts(
        locals: LocalBindingTable,
        inputLiteralRanges: [Range<AbsolutePosition>]
    ) -> [LocalBindingFact] {
        let literals = locals.literalInitializers()
        let mutatedLiterals = locals.mutatedValueLiterals()
        let comparisons = locals.comparisonExpectedOperands()
        let useCounts = locals.useCounts()
        let indexes = { (nodes: [ExprSyntax]) -> [Int] in
            let ranges = nodes.map { $0.positionAfterSkippingLeadingTrivia..<$0.endPositionBeforeTrailingTrivia }
            return inputLiteralRanges.indices.filter { index in
                ranges.contains { $0.contains(inputLiteralRanges[index].lowerBound) }
            }
        }
        return locals.facts().map { fact in
            var fact = fact
            let uses = (useCounts[fact.id] ?? 0) - (messageUses[fact.id] ?? 0)
            guard uses > 0 else {
                return fact
            }
            let operandUses = wholeOperandUses[fact.id] ?? []
            if let initializer = literals[fact.id], !operandUses.isEmpty {
                fact.expectedLiteralInputs = indexes(initializer)
            } else if let values = mutatedLiterals[fact.id], !operandUses.isEmpty {
                let promoted = operandUses.sorted().compactMap { $0 < values.count ? values[$0] : nil }
                fact.expectedLiteralInputs = indexes(promoted.flatMap(\.self))
            } else if let operands = comparisons[fact.id], wholeTruthSubjectUses[fact.id, default: 0] > 0 {
                fact.expectedLiteralInputs = indexes(operands)
            }
            return fact
        }
    }
}
