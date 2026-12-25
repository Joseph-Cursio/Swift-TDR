import RevidCore

/// D12 binding pairing: pairs the local bindings of the base and head versions of one test,
/// then rewrites the `⟨id⟩` placeholders of either side so the two read alike.
///
/// Bindings pair one to one, first by name (``pairingByName(base:head:)``: an equal pairing
/// definition first, then in declaration order) when their kinds are compatible and, when either
/// has mutations, their pairing definitions are equal, unless the name was re-pointed at the value
/// another base local had: then the two bindings with that value pair; then by
/// identical pairing definition among the rest, with definitions compared as rewritten under the
/// pairs found so far, until no new pair appears. Closure parameters pair only by definition
/// (their call's receiver, name and other arguments), so a `seq.forEach` parameter pairs with a
/// for-in variable over `seq`.
///
/// A use after only `m` of a binding's mutations is written `⟨id~m⟩` (a mutation after every use
/// is dropped at extraction): paired, it reads `⟨Pk~m⟩`; unpaired, as its form cut after `m`
/// mutations. So moving a mutation across an assertion changes what the assertion reads.
///
/// Rewriting: a paired binding reads `⟨Pk⟩` (k numbers the pairs by base id); an unpaired
/// binding with an inline form reads as that form, inlined recursively up to ``maximumDepth``
/// (deeper: `⟨?name⟩`), without parentheses when it fills a whole operand or argument or is a
/// postfix chain such as `lint ( "x" ) . issues`, and with its relative closure parameters
/// (`$d.i`) shifted by the closures between the use and the text root (`⟨id@k⟩`); an unpaired
/// binding with none (a pattern binding of unknown source) reads as the marked spelling
/// `⟨=name#group⟩` (`r` appended when mutated), which never equals a non-local name or a binding
/// it could not have paired with. So a paired binding is the same value whatever its initializer
/// became, and extracting or inlining a local reads the same. A whole comparison operand or
/// tolerance that is a local whose inline form is a single literal reads as that literal, an
/// expected value, paired or not, decided per use; so does a mutated local whose value at that use
/// is a literal assignment. A truth or `false` assertion whose whole subject is a comparison local
/// reads as that comparison (negated for `false`), paired or not. Known limit: a binding without
/// mutations that keeps its name while its initializer becomes one no base local had reads the
/// same: a renamed helper looks no different.
struct LocalBindingPairing {
    /// Which version a text comes from.
    enum Side {
        case base
        case head
    }

    /// Which form of an unpaired binding a rewrite inlines.
    private enum Form {
        /// Literals masked: the key definition pairing compares.
        case definition
        /// Literal values kept: what subjects, expected values and input literals read.
        case inline
    }

    /// Where a placeholder sits in the text being rewritten.
    private struct Use {
        /// 1 for a use in the text being compared, one more per inlining level.
        var depth: Int
        var form: Form
        /// The placeholder fills a whole operand or argument.
        var fillsWhole: Bool
        /// The closures between the use and the text root.
        var closures: Int
        /// How many of the binding's mutations come before the use; `nil` for all of them.
        var mutations: Int?
    }

    /// D12: how deep unpaired definitions are inlined inside definitions.
    static let maximumDepth = 3

    /// Tokens after which a placeholder starts a whole operand or argument.
    private static let operandStarts: Set<String> = ["(", "[", ",", ":", "{", "?", "=", "return"]
    /// Tokens before which a placeholder ends a whole operand or argument.
    private static let operandEnds: Set<String> = [")", "]", ",", "}", ":", ";"]

    let base: [Int: LocalBindingFact]
    let head: [Int: LocalBindingFact]
    /// Base id → pair index; head id → pair index.
    private var baseLabels: [Int: Int] = [:]
    private var headLabels: [Int: Int] = [:]
    /// D12: the bindings of each side that a re-pointed name touches (``NamePairs/repointed``).
    private var baseRepointed: Set<Int> = []
    private var headRepointed: Set<Int> = []

    init(base: [LocalBindingFact], head: [LocalBindingFact]) {
        self.base = Dictionary(base.map { ($0.id, $0) }) { first, _ in first }
        self.head = Dictionary(head.map { ($0.id, $0) }) { first, _ in first }
        let baseCandidates = base.sorted { $0.id < $1.id }
        let headCandidates = head.sorted { $0.id < $1.id }
        let named = pairingByName(base: baseCandidates, head: headCandidates)
        var pairs = named.pairs
        var pairedHead = Set(pairs.values)
        setLabels(pairs)
        // Each pass compares definitions rewritten under the pairs of the passes before it.
        var foundPair = true
        while foundPair {
            foundPair = false
            var headKeys: [(id: Int, key: String)] = headCandidates.compactMap { candidate in
                guard !pairedHead.contains(candidate.id), let definition = candidate.definition else {
                    return nil
                }
                return (candidate.id, rewrite(definition, side: .head, depth: 1, form: .definition))
            }
            for binding in baseCandidates where pairs[binding.id] == nil {
                guard let definition = binding.definition else {
                    continue
                }
                let key = rewrite(definition, side: .base, depth: 1, form: .definition)
                if let position = headKeys.firstIndex(where: { $0.key == key }) {
                    pairs[binding.id] = headKeys[position].id
                    pairedHead.insert(headKeys[position].id)
                    headKeys.remove(at: position)
                    foundPair = true
                }
            }
            setLabels(pairs)
        }
        guard !named.repointed.isEmpty else {
            return
        }
        baseRepointed = Set(base.filter { named.repointed.contains($0.name) && $0.kind != .closureParameter }.map(\.id))
        headRepointed = Set(head.filter { named.repointed.contains($0.name) && $0.kind != .closureParameter }.map(\.id))
        for (baseID, headID) in pairs where baseRepointed.contains(baseID) || headRepointed.contains(headID) {
            baseRepointed.insert(baseID)
            headRepointed.insert(headID)
        }
    }

    /// `fact` with the placeholders in its subject, expected values and tolerance rewritten, a
    /// truth or `false` assertion on a comparison local read as that comparison, and each whole comparison
    /// operand or tolerance that is a literal local read as its value; with what the re-pointed
    /// locals of its subject, as read, stand for.
    func compared(_ fact: AssertionFact, side: Side) -> ComparedAssertion {
        var rewritten = promotingLiteralOperands(readingComparisonLocal(fact, side: side), side: side)
        var repointed: [String] = []
        if !AssertionSignature.subjectIsOracle(rewritten) {
            for referent in repointedReferents(in: rewritten.subject, side: side) where !repointed.contains(referent) {
                repointed.append(referent)
            }
        }
        rewritten.subject = rewrite(rewritten.subject, side: side)
        rewritten.expected = rewritten.expected.map { rewrite($0, side: side) }
        rewritten.tolerance = rewritten.tolerance.map { tolerance in
            literalForm(ofOperand: tolerance, side: side) ?? rewrite(tolerance, side: side)
        }
        return ComparedAssertion(fact: rewritten, repointed: repointed)
    }

    /// `text` with every placeholder `⟨id⟩` of `side` rewritten.
    func rewrite(_ text: String, side: Side) -> String {
        rewrite(text, side: side, depth: 1, form: .inline)
    }

    /// D12, D13: the input literals of `side` with their placeholders rewritten, leaving out the
    /// literals that read as expected values: those of each literal local read as an expected
    /// value at some use, and the expected operands of each comparison local read as its
    /// comparison at some use.
    func rewriteInputs(_ inputs: [String], side: Side) -> [String] {
        let bindings = side == .base ? base : head
        let dropped = Set(bindings.values.flatMap(\.expectedLiteralInputs))
        return inputs.indices.filter { !dropped.contains($0) }.map { rewrite(inputs[$0], side: side) }
    }

    /// D12: what each re-pointed local in `text` stands for, in order: the locals of a
    /// comparison with an expected literal, whose subject is otherwise no part of the signature.
    func repointedReferents(in text: String, side: Side, depth: Int = 1) -> [String] {
        let (bindings, labels, repointed) = side == .base
            ? (base, baseLabels, baseRepointed) : (head, headLabels, headRepointed)
        guard !repointed.isEmpty, depth <= Self.maximumDepth else {
            return []
        }
        return PlaceholderSpelling.placeholders(in: text).flatMap { spelling, placeholder -> [String] in
            if repointed.contains(placeholder.id) {
                return [rewrite(spelling, side: side)]
            }
            guard labels[placeholder.id] == nil, let inlineForm = bindings[placeholder.id]?.inlineForm else {
                return []
            }
            return repointedReferents(in: inlineForm, side: side, depth: depth + 1)
        }
    }

    /// `text` as compared before any binding is paired: every local reads as its form.
    func unpairedText(of binding: LocalBindingFact, side: Side, masked: Bool) -> String? {
        (masked ? binding.definition : binding.inlineForm).map {
            rewrite($0, side: side, depth: 1, form: masked ? .definition : .inline)
        }
    }

    // MARK: Private

    private mutating func setLabels(_ pairs: [Int: Int]) {
        baseLabels = [:]
        headLabels = [:]
        for (index, baseID) in pairs.keys.sorted().enumerated() {
            baseLabels[baseID] = index
            if let headID = pairs[baseID] {
                headLabels[headID] = index
            }
        }
    }

    /// D12: a truth or `false` assertion whose whole subject is a local standing for a comparison
    /// reads as that comparison, negated for `false`, paired or not: `let ok = a == b;
    /// #expect(ok)` is `#expect(a == b)`, and `#expect(!ok)` is `#expect(!(a == b))`, a `false`
    /// assertion whose subject is the comparison with its literals kept.
    private func readingComparisonLocal(_ fact: AssertionFact, side: Side) -> AssertionFact {
        guard fact.relation == "truth" || fact.relation == "false", fact.expected.isEmpty,
              let id = PlaceholderSpelling.loneID(fact.subject),
              let binding = (side == .base ? base : head)[id],
              let comparison = binding.comparison else {
            return fact
        }
        var read = fact
        if fact.relation == "false" {
            read.subject = binding.inlineForm ?? fact.subject
            return read
        }
        read.relation = comparison.relation
        read.subject = comparison.subject
        read.expected = comparison.expected
        return read
    }

    /// D12: in a comparison with no expected literal, an operand that is exactly a local whose
    /// inline form is a single literal becomes that expected value, paired or not. A literal
    /// first operand of an ordering relation mirrors it, as at extraction (`5 < x` reads `x > 5`).
    private func promotingLiteralOperands(_ fact: AssertionFact, side: Side) -> AssertionFact {
        guard ConditionAnalyzer.comparisonOperators.contains(fact.relation), fact.expected.isEmpty else {
            return fact
        }
        let separator = " , "
        guard let range = fact.subject.firstRange(of: separator) else {
            return fact
        }
        let left = String(fact.subject[..<range.lowerBound])
        let right = String(fact.subject[range.upperBound...])
        let leftLiteral = literalForm(ofOperand: left, side: side)
        // The first top-level ` , ` separates the operands only when the first operand is a lone
        // placeholder; otherwise find the last one for a lone placeholder second operand.
        if let leftLiteral {
            var promoted = fact
            if let rightLiteral = literalForm(ofOperand: right, side: side) {
                promoted.expected = [leftLiteral, rightLiteral]
                promoted.subject = ""
            } else {
                promoted.expected = [leftLiteral]
                promoted.subject = right
                promoted.relation = ConditionAnalyzer.mirroredRelations[fact.relation] ?? fact.relation
            }
            return promoted
        }
        guard let last = fact.subject.ranges(of: separator).last,
              let rightLiteral = literalForm(ofOperand: String(fact.subject[last.upperBound...]), side: side) else {
            return fact
        }
        var promoted = fact
        promoted.expected = [rightLiteral]
        promoted.subject = String(fact.subject[..<last.lowerBound])
        return promoted
    }

    /// The literal value of `operand` when it is exactly the placeholder of a local of `side`
    /// whose value there is a single literal: a literal local's inline form, or a mutated local's
    /// value after the mutations before that use (``LocalBindingFact/valueLiterals``).
    private func literalForm(ofOperand operand: String, side: Side) -> String? {
        guard let placeholder = PlaceholderSpelling(whole: operand), placeholder.closures == 0,
              let binding = (side == .base ? base : head)[placeholder.id] else {
            return nil
        }
        if binding.mutations.isEmpty {
            return binding.isLiteral ? binding.inlineForm : nil
        }
        let index = placeholder.mutations ?? binding.mutations.count
        return index < binding.valueLiterals.count ? binding.valueLiterals[index] : nil
    }

    private func rewrite(_ text: String, side: Side, depth: Int, form: Form) -> String {
        guard text.contains("⟨") else {
            return text
        }
        var result = ""
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "⟨") {
            result += rest[..<open]
            let afterOpen = rest.index(after: open)
            guard let close = rest[afterOpen...].firstIndex(of: "⟩"),
                  let placeholder = PlaceholderSpelling(content: rest[afterOpen..<close]) else {
                result.append("⟨")
                rest = rest[afterOpen...]
                continue
            }
            let after = rest[rest.index(after: close)...]
            let fillsWhole = Self.operandStarts.contains(PlaceholderSpelling.lastToken(of: text[..<open]) ?? "(")
                && Self.operandEnds.contains(PlaceholderSpelling.firstToken(of: after) ?? ")")
            let use = Use(
                depth: depth,
                form: form,
                fillsWhole: fillsWhole,
                closures: placeholder.closures,
                mutations: placeholder.mutations
            )
            result += render(placeholder.id, side: side, use: use) ?? String(rest[open...close])
            rest = after
        }
        return result + rest
    }

    /// What a use of the binding `id` of `side` reads as, or `nil` for an unknown id (left as
    /// written).
    private func render(_ id: Int, side: Side, use: Use) -> String? {
        let (bindings, labels) = side == .base ? (base, baseLabels) : (head, headLabels)
        guard let binding = bindings[id] else {
            return nil
        }
        if let label = labels[id] {
            return "⟨P\(label)\(use.mutations.map { "~\($0)" } ?? "")⟩"
        }
        guard let whole = use.form == .definition ? binding.definition : binding.inlineForm else {
            // D12: the marked spelling carries what blocks name pairing.
            return "⟨=\(binding.name)#\(binding.kind.pairingGroup)\(binding.isReassigned ? "r" : "")⟩"
        }
        guard use.depth <= Self.maximumDepth else {
            return "⟨?\(binding.name)⟩"
        }
        // D12: a use after only some of the mutations reads the value they leave.
        let separators = whole.ranges(of: LocalBindingFact.mutationSeparator)
        let text = use.mutations.map { count in
            count < separators.count ? String(whole[..<separators[count].lowerBound]) : whole
        } ?? whole
        let inlined = PlaceholderSpelling.shiftingClosureParameters(
            rewrite(text, side: side, depth: use.depth + 1, form: use.form),
            by: use.closures
        )
        return use.fillsWhole || PostfixChain.matches(inlined) ? inlined : "( \(inlined) )"
    }
}
