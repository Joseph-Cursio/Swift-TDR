import TDReviewCore

/// D12: the functions, members, types, and properties or globals that a local's value or a compared value names, also
/// through the locals it is computed from.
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
        /// `store`, which is no local: a property of the suite or a global.
        case value

        var isBareCall: Bool {
            if case .call = self {
                return true
            }
            return false
        }
    }

    private(set) var uses: [String: Set<Use>] = [:]
    /// The locals its own definition mentions.
    private var locals: Set<Int> = []

    private init(uses: [String: Set<Use>]) {
        self.uses = uses
    }

    /// What `definition` itself names.
    private init(in definition: String?) {
        let tokens = (definition ?? "").split(separator: " ")
        for (index, token) in tokens.enumerated() {
            if let local = PlaceholderSpelling(whole: String(token)) {
                locals.insert(local.id)
            } else {
                let found = Self.uses(of: index, in: tokens)
                if !found.isEmpty {
                    uses[token.filter { $0 != "`" && $0 != "$" }, default: []].formUnion(found)
                }
            }
        }
    }

    /// The names of each of `bindings`, by its id.
    static func all(in bindings: [Int: LocalBindingFact]) -> [Int: Self] {
        var names = bindings.mapValues { Self(in: $0.definition) }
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
        return names.filter { bindings[$0.key].map(isFollowed) == true }
    }

    /// The names in `definition`, also through the locals it mentions, whose own are `locals`.
    static func of(_ definition: String, locals: [Int: Self]) -> Self {
        var names = Self(in: definition)
        for local in names.locals {
            names.uses.merge(locals[local]?.uses ?? [:]) { $0.union($1) }
        }
        return names
    }

    func subtracting(_ other: Self) -> Self {
        Self(uses: uses.filter { other.uses[$0.key] == nil })
    }

    /// Only the functions, members and types, but for those of `names` that are written without a receiver.
    func called(except names: Set<String> = []) -> Self {
        Self(uses: uses.filter { name, uses in
            uses.contains { $0 != .value && !(names.contains(name) && $0.isBareCall) }
        })
    }

    /// Only the properties of the suite and the globals that are written without a receiver, but for `names`.
    func values(except names: Set<String>) -> Self {
        Self(uses: uses.filter { $0.value.contains(.value) && !names.contains($0.key) })
    }

    private static func isFollowed(_ binding: LocalBindingFact) -> Bool {
        binding.kind != .nestedFunction && binding.kind != .closureParameter
    }

    /// How the name at `index` is used; none for a token that is no name. `self.total` can be what `total` is, and any
    /// type's member, as a superclass may be outside the test code.
    private static func uses(of index: Int, in tokens: [Substring]) -> Set<Use> {
        let isOfSelf = index > 1 && tokens[index - 1] == "." && tokens[index - 2] == "self"
        return Set([
            use(of: index, in: tokens, after: index > 0 ? tokens[index - 1] : ""),
            isOfSelf ? use(of: index, in: tokens, after: "") : nil,
        ].compactMap(\.self))
    }

    private static func use(of index: Int, in tokens: [Substring], after previous: Substring) -> Use? {
        // `$total` is the projected value of `total`; `$0` and `$0.1` are closure parameters.
        let name = tokens[index].hasPrefix("$") ? tokens[index].dropFirst() : tokens[index]
        guard let first = name.first, first.isLetter || first == "_" || first == "`", name != "self" else {
            return nil
        }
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
        if isCalled {
            return .call(labels(after: index, in: tokens))
        }
        return first.isUppercase ? .type : isLabel(index, in: tokens) ? nil : .value
    }

    /// Whether the token at `index` labels an argument, as `from` in `load(from: url)`. In `a ? b : c` and `[a: 1]` it
    /// is a value.
    static func isLabel(_ index: Int, in tokens: [Substring]) -> Bool {
        guard index > 0, index + 1 < tokens.count, tokens[index + 1] == ":",
              ["(", ","].contains(tokens[index - 1]) else {
            return false
        }
        var depth = 0
        for token in tokens[..<index].reversed() {
            if [")", "]", "}"].contains(token) {
                depth += 1
            } else if ["(", "[", "{"].contains(token) {
                guard depth > 0 else {
                    return token == "("
                }
                depth -= 1
            }
        }
        return false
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
