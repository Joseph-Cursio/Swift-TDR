/// E149 (#110): what an edit of a parameterised test's parameter list did. The list says what each value of
/// `arguments:` means, so the same body with the same values can check something else.
struct ParametersEdit {
    /// The CL-3 reason, or `nil` when every value still means what it did: a parameter that is renamed together with
    /// its uses is the same, and so is one with another argument label.
    let reason: String?
    /// The head test for the comparator: with the names that the base has, when its parameters were only renamed.
    let head: InventoryEntry

    init(base: InventoryEntry, head: InventoryEntry, comparator: any BodyComparator) {
        guard let old = base.arguments, let new = head.arguments else {
            (reason, self.head) = (nil, head)
            return
        }
        let hasSameTypes = old.declared.count == new.declared.count && zip(old.declared, new.declared).allSatisfy {
            Self.isSameType($0.type, $1.type, comparator: comparator)
        }
        let hasSameBody = base.bodyHash == head.bodyHash && old.declared == new.declared
        guard hasSameTypes, hasSameBody || old.positionalBody == new.positionalBody else {
            let isEdit = !hasSameTypes || Self.hasTradedNames(base: base, head: head)
            reason = isEdit ? "parameters changed: \(Self.list(old)) → \(Self.list(new))" : nil
            self.head = head
            return
        }
        reason = nil
        self.head = Self.withNames(of: base, in: head)
    }

    /// `comparison` with the ``reason``: an edit of the input, and beside an assertion that reads `stricter` a change,
    /// as the assertion says nothing about values that now mean something else (E138).
    func read(_ comparison: BodyComparison) -> BodyComparison {
        guard let reason else { return comparison }
        var read = comparison
        switch comparison.kind {
        case .structural:
            read = BodyComparison(kind: .input, direction: nil, reasons: [])

        case .input:
            read.direction = nil

        case .assertive:
            read.direction = comparison.direction == .stricter ? .changed : comparison.direction
        }
        read.reasons.append(reason)
        return read
    }

    private static func list(_ facts: ArgumentsFacts) -> String {
        "(" + facts.declared.map { "\($0.name): \($0.spelling)" }.joined(separator: ", ") + ")"
    }

    private static func isSameType(_ old: [String], _ new: [String], comparator: any BodyComparator) -> Bool {
        old == new || (old.count == new.count && zip(old, new).allSatisfy { old, new in
            old == new || comparator.isRenamedType(from: old, to: new)
        })
    }

    /// A name stands for another value than it did. Where the body was edited too, only a name that both lists have
    /// tells.
    private static func hasTradedNames(base: InventoryEntry, head: InventoryEntry) -> Bool {
        let (old, new) = ((base.arguments?.declared ?? []).map(\.name), (head.arguments?.declared ?? []).map(\.name))
        return old != new && (base.bodyHash == head.bodyHash || old.indices.contains { index in
            old[index] != new[index] && new.contains(old[index])
        })
    }

    /// `head`, whose body is that of `base` but for the names of the parameters, as if they had kept them. As it is
    /// when the assertion helpers that are read as part of it differ (E106).
    private static func withNames(of base: InventoryEntry, in head: InventoryEntry) -> InventoryEntry {
        func helpers(_ entry: InventoryEntry) -> [String] {
            (entry.fold?.helpers ?? []).map { $0.name + " " + $0.textHash }
        }
        var named = head
        if base.bodyHash != head.bodyHash {
            guard base.arguments?.declared != head.arguments?.declared, helpers(base) == helpers(head),
                  (base.fold == nil) == (head.fold == nil) else {
                return head
            }
            (named.bodyHash, named.body, named.fold) = (base.bodyHash, base.body, base.fold)
        }
        // So that added cases read as they do beside the same parameters (E138).
        named.arguments?.parameters = base.arguments?.parameters
        return named
    }
}
