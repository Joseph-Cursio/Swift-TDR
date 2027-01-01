import TDReviewCore

/// D12: the functions, members and types a local's value names, through the other locals it is computed from.
///
/// Read from the pairing definition, whose literals are masked and whose locals are placeholders. A nested function
/// or a closure parameter is a local, so neither is among them, nor is what a nested function's body calls.
struct CalledNames {
    /// How a name is written, which says what can declare it.
    enum Use: Hashable {
        /// `validate(s, strict: true)`, or `Report(…)`: with its argument labels, `_` for none. `Report<Int>` and
        /// `Report.init(…)` too, with no labels.
        case call([String])
        /// `.validate(…)`, with the type it is called on when that is written: `Checker.validate(…)`.
        case memberCall([String], receiver: String?)
        /// `.errors`
        case member(receiver: String?)
        /// `Report` in `Report.make(…)` or `as? Report`.
        case type
    }

    private(set) var uses: [String: Set<Use>] = [:]
    /// The locals its own definition mentions.
    private var locals: Set<Int> = []

    private init(uses: [String: Set<Use>]) {
        self.uses = uses
    }

    /// What the definition of `binding` itself names.
    private init(in binding: LocalBindingFact) {
        let tokens = (binding.definition ?? "").split(separator: " ")
        for (index, token) in tokens.enumerated() {
            if let local = PlaceholderSpelling(whole: String(token)) {
                locals.insert(local.id)
            } else if let use = Self.use(of: index, in: tokens) {
                uses[token.filter { $0 != "`" }, default: []].insert(use)
            }
        }
    }

    /// The names of each of `bindings`, by its id.
    static func all(in bindings: [Int: LocalBindingFact]) -> [Int: Self] {
        var names = bindings.mapValues(Self.init(in:))
        let steps = names.keys.sorted().flatMap { id in
            (names[id]?.locals ?? []).filter { $0 != id && bindings[$0].map(isFollowed) == true }.sorted()
                .map { (id: id, local: $0) }
        }
        // A local is computed from earlier ones, so one pass finds all but what a mutation reads from a later one.
        var isComplete = false
        while !isComplete {
            isComplete = true
            for step in steps {
                for (name, added) in names[step.local]?.uses ?? [:]
                where names[step.id]?.uses[name]?.isSuperset(of: added) != true {
                    names[step.id]?.uses[name, default: []].formUnion(added)
                    isComplete = false
                }
            }
        }
        return names
    }

    func subtracting(_ other: Self) -> Self {
        Self(uses: uses.filter { other.uses[$0.key] == nil })
    }

    private static func isFollowed(_ binding: LocalBindingFact) -> Bool {
        binding.kind != .nestedFunction && binding.kind != .closureParameter
    }

    private static func use(of index: Int, in tokens: [Substring]) -> Use? {
        guard let first = tokens[index].first, first.isLetter || first == "_" || first == "`" else {
            return nil
        }
        let previous = index > 0 ? tokens[index - 1] : ""
        // A macro (`#require`) is no function of the package's.
        guard previous != "#" else {
            return nil
        }
        let following = index + 1 < tokens.count ? tokens[index + 1] : ""
        let isConstructed = following == "<" || tokens[(index + 1)...].starts(with: [".", "init", "("])
        let isCalled = following == "(" || following == "{" || (first.isUppercase && isConstructed)
        if previous == "." {
            let receiver = index > 1 && tokens[index - 2].first?.isUppercase == true ? String(tokens[index - 2]) : nil
            return isCalled
                ? .memberCall(labels(after: index, in: tokens), receiver: receiver) : .member(receiver: receiver)
        }
        return isCalled ? .call(labels(after: index, in: tokens)) : first.isUppercase ? .type : nil
    }

    /// The labels of the parenthesised arguments that follow the name at `index`; none before a trailing closure.
    private static func labels(after index: Int, in tokens: [Substring]) -> [String] {
        var labels: [String] = []
        guard tokens[index + 1] == "(" else {
            return labels
        }
        var depth = 0
        for position in (index + 1)..<tokens.count {
            let token = tokens[position]
            if depth == 1, token != ")", tokens[position - 1] == "(" || tokens[position - 1] == "," {
                let isLabelled = position + 1 < tokens.count && tokens[position + 1] == ":"
                labels.append(isLabelled ? String(token) : "_")
            }
            if ["(", "[", "{"].contains(token) {
                depth += 1
            } else if [")", "]", "}"].contains(token) {
                depth -= 1
                if depth == 0 {
                    break
                }
            }
        }
        return labels
    }
}
