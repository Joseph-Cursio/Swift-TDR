import TDReviewCore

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
/// became, unless the two are split (``SplitPairs``), and extracting or inlining a local reads the same. A
/// whole comparison operand or tolerance that is a local whose inline form is a single literal reads as that
/// literal, an expected value, paired or not, decided per use; so does a mutated local whose value at that use
/// is a literal assignment. A truth or `false` assertion whose whole subject is a comparison local
/// reads as that comparison (negated for `false`), paired or not.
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
        /// Literal values kept: what subjects and expected values read.
        case inline
        /// As ``inline``, for input literals: a pair that was split still reads as one local.
        case input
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
    /// The pairs in the order of their indices.
    private var labelled: [(base: Int, head: Int)] = []
    /// D12: the bindings of each side that a re-pointed name touches (``NamePairs/repointed``) or whose pair was
    /// split.
    private(set) var baseRepointed: Set<Int> = []
    private(set) var headRepointed: Set<Int> = []
    /// D12: the pairs by name that don't stand for the same thing.
    private var split = SplitPairs()
    /// D13: a use of a literal local reads another literal than it did.
    private(set) var changesLiteralReads = false
    /// E148: so it does, and not only because lists gained elements.
    private(set) var swapsLiteralReads = false
    /// The test's own parameters, by the names that both versions have.
    let parameters: Set<String>
    /// Those of either version.
    let allParameters: Set<String>

    /// `declarations` are the package's, for names that call another function (D12); `nil` when they aren't known.
    /// `literalReads` are each side's ``BodyFacts/literalReads``.
    init(
        base: [LocalBindingFact],
        head: [LocalBindingFact],
        literalReads: (base: [Int], head: [Int]) = ([], []),
        parameters: (base: Set<String>, head: Set<String>) = ([], []),
        declarations: PackageDeclarations? = nil
    ) {
        self.parameters = parameters.base.intersection(parameters.head)
        allParameters = parameters.base.union(parameters.head)
        self.base = Dictionary(base.map { ($0.id, $0) }) { first, _ in first }
        self.head = Dictionary(head.map { ($0.id, $0) }) { first, _ in first }
        let baseCandidates = base.sorted { $0.id < $1.id }
        let headCandidates = head.sorted { $0.id < $1.id }
        let named = pairingByName(base: baseCandidates, head: headCandidates, literalReads: literalReads)
        changesLiteralReads = named.changesLiteralReads
        swapsLiteralReads = named.swapsLiteralReads
        if let declarations {
            split.formUnion(otherFunctions(in: named.pairs, declarations: declarations))
        }
        // A pair is split when one it is computed from is, so again until none is.
        var followed: [Int: Int] = [:]
        repeat {
            split.formUnion(followed)
            var pairs = named.pairs.filter { !split.contains(base: $0.key) }
            pairByDefinition(&pairs, base: baseCandidates, head: headCandidates)
            markRepointed(pairs, names: named.repointed)
            let unsplit = named.pairs.filter { !split.contains(base: $0.key) }
            followed = otherValues(in: unsplit).merging(otherVariables(in: unsplit)) { first, _ in first }
        } while !followed.isEmpty
    }

    /// `fact` with the placeholders in its subject, expected values and tolerance rewritten, a
    /// truth or `false` assertion on a comparison local read as that comparison, and each whole comparison
    /// operand or tolerance that is a literal local read as its value; with what the re-pointed
    /// locals of its subject, as read, stand for.
    func compared(_ fact: AssertionFact, side: Side) -> ComparedAssertion {
        var rewritten = promotingLiteralOperands(readingComparisonLocal(fact, side: side), side: side)
        var repointed: [String] = []
        let definition = rewritten.subjectDefinition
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
        return ComparedAssertion(fact: rewritten, repointed: repointed, definition: definition)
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
        indexedInputs(inputs, side: side).map(\.text)
    }

    /// ``rewriteInputs(_:side:)``, each with its index in `inputs`.
    func indexedInputs(_ inputs: [String], side: Side) -> [(index: Int, text: String)] {
        let bindings = side == .base ? base : head
        let dropped = Set(bindings.values.flatMap(\.expectedLiteralInputs))
        return inputs.indices.filter { !dropped.contains($0) }
            .map { ($0, rewrite(inputs[$0], side: side, depth: 1, form: .input)) }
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

    /// The pairing definition of `binding` under the pairs found.
    func rewrittenDefinition(of binding: LocalBindingFact, side: Side) -> String? {
        binding.definition.map { rewrite($0, side: side, depth: 1, form: .definition) }
    }

    /// The bindings of the pair that `⟨Pk⟩` stands for.
    func pair(labelled label: Int) -> (base: LocalBindingFact, head: LocalBindingFact)? {
        guard labelled.indices.contains(label), let old = base[labelled[label].base],
              let new = head[labelled[label].head] else {
            return nil
        }
        return (old, new)
    }

    /// Whether the base's local `old` and the head's `new` are one pair.
    func isPaired(_ old: Int, _ new: Int) -> Bool {
        baseLabels[old].map { $0 == headLabels[new] } ?? false
    }

    /// The value of `binding` with every other local inlined, whatever is paired.
    func value(of binding: LocalBindingFact, side: Side) -> String? {
        var unpaired = self
        (unpaired.baseLabels, unpaired.headLabels, unpaired.split) = ([:], [:], SplitPairs())
        return unpaired.unpairedText(of: binding, side: side, masked: false)
    }

    /// `text` as compared before any binding is paired: every local reads as its form.
    func unpairedText(of binding: LocalBindingFact, side: Side, masked: Bool) -> String? {
        (masked ? binding.definition : binding.inlineForm).map {
            rewrite($0, side: side, depth: 1, form: masked ? .definition : .inline)
        }
    }

    // MARK: Private

    /// Adds to `pairs` those of the rest that have one pairing definition, and labels them all.
    private mutating func pairByDefinition(
        _ pairs: inout [Int: Int], base: [LocalBindingFact], head: [LocalBindingFact]
    ) {
        var pairedHead = Set(pairs.values)
        setLabels(pairs)
        // Each pass compares definitions rewritten under the pairs of the passes before it.
        var foundPair = true
        while foundPair {
            foundPair = false
            var headKeys: [(id: Int, key: String)] = head.compactMap { candidate in
                guard !pairedHead.contains(candidate.id), let definition = candidate.definition else {
                    return nil
                }
                return (candidate.id, rewrite(definition, side: .head, depth: 1, form: .definition))
            }
            for binding in base where pairs[binding.id] == nil {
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
    }

    private mutating func markRepointed(_ pairs: [Int: Int], names: Set<String>) {
        guard !names.isEmpty || !split.isEmpty else {
            return
        }
        func isRepointed(_ binding: LocalBindingFact) -> Bool {
            names.contains(binding.name) && binding.kind != .closureParameter
        }
        baseRepointed = Set(base.values.filter(isRepointed).map(\.id)).union(split.baseIDs)
        headRepointed = Set(head.values.filter(isRepointed).map(\.id)).union(split.headIDs)
        for (baseID, headID) in pairs where baseRepointed.contains(baseID) || headRepointed.contains(headID) {
            baseRepointed.insert(baseID)
            headRepointed.insert(headID)
        }
    }

    private mutating func setLabels(_ pairs: [Int: Int]) {
        baseLabels = [:]
        headLabels = [:]
        labelled = pairs.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        for (index, baseID) in pairs.keys.sorted().enumerated() {
            baseLabels[baseID] = index
            if let headID = pairs[baseID] {
                headLabels[headID] = index
            }
        }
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
        let splitLabel = split.label(of: id, side: side)
        if use.form == .input, let splitLabel {
            return splitLabel
        }
        if let label = labels[id] {
            return "⟨P\(label)\(use.mutations.map { "~\($0)" } ?? "")⟩"
        }
        guard let whole = use.form == .definition ? binding.definition : binding.inlineForm else {
            // D12: the marked spelling carries what blocks name pairing.
            return "⟨=\(binding.name)#\(binding.kind.pairingGroup)\(binding.isReassigned ? "r" : "")⟩"
        }
        guard use.depth <= Self.maximumDepth else {
            return splitLabel == nil ? "⟨?\(binding.name)⟩" : "⟨?\(binding.name)#\(side)⟩"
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
