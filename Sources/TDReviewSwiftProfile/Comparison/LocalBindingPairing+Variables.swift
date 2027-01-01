import TDReviewCore

/// D12 (#119): one expression of other variables.
extension LocalBindingPairing {
    /// The variable a local stands for.
    private enum Root: Equatable {
        case local(Int)
        case named(String)
    }

    /// The variables that differ between two rewritten texts that are otherwise one expression, when each is in both
    /// versions of the test: a paired local, or a parameter of the test. `nil` for any other difference, and when each
    /// is the same variable written another way.
    func variableReplacement(from old: String, to new: String) -> NameReplacement? {
        guard old != new else {
            return nil
        }
        let (before, after) = (old.split(separator: " "), new.split(separator: " "))
        guard before.count == after.count else {
            return nil
        }
        var replaced = NameReplacement(old: [], new: [])
        var isInString = false
        for index in before.indices {
            if before[index] == "\"" {
                isInString.toggle()
            }
            guard before[index] != after[index] else {
                continue
            }
            guard let name = variable(at: index, in: before, side: .base, isInString: isInString),
                  let otherName = variable(at: index, in: after, side: .head, isInString: isInString) else {
                return nil
            }
            guard name != otherName, isInBoth(name, or: otherName),
                  !isSameVariable(before[index], after[index]) else {
                continue
            }
            if !replaced.old.contains(name) { replaced.old.append(name) }
            if !replaced.new.contains(otherName) { replaced.new.append(otherName) }
        }
        return replaced.old.isEmpty ? nil : replaced
    }

    /// Whether `old` is still a name at head, or `new` already was one at base. Where all names are new, the locals
    /// were paired by their definitions in order, which may be one off.
    private func isInBoth(_ old: String, or new: String) -> Bool {
        func isVariable(_ name: String, in bindings: [Int: LocalBindingFact], _ parameters: Set<String>) -> Bool {
            parameters.contains(name) || bindings.values.contains { Self.plainName($0) == name }
        }
        return isVariable(old, in: head, parameters) || isVariable(new, in: base, parameters)
    }

    /// Without the folded helper it is in.
    private static func plainName(_ binding: LocalBindingFact) -> String {
        binding.name.split(separator: ":").last.map(String.init) ?? binding.name
    }

    /// The name of the variable that the token at `index` stands for.
    private func variable(at index: Int, in tokens: [Substring], side: Side, isInString: Bool) -> String? {
        if let binding = binding(tokens[index], side: side) {
            return Self.plainName(binding)
        }
        let isMember = index > 0 && tokens[index - 1] == "."
        let isVariable = !isInString && !isMember && !CalledNames.isLabel(index, in: tokens)
        return isVariable && parameters.contains(String(tokens[index])) ? String(tokens[index]) : nil
    }

    /// One is the other's alias, or both have one value that no call gave: `gen.next()` gives another one each time.
    private func isSameVariable(_ token: Substring, _ other: Substring) -> Bool {
        let (old, new) = (root(of: token, side: .base), root(of: other, side: .head))
        if case let (.local(oldID), .local(newID)) = (old, new) {
            if isPaired(oldID, newID) {
                return true
            }
        } else if old == new {
            return true
        }
        guard let before = binding(token, side: .base)?.inlineForm,
              let after = binding(other, side: .head)?.inlineForm else {
            return false
        }
        // The locals they are computed from stay locals, whose own values were computed once.
        let value = Self.unwrapped(rewrite(before, side: .base))
        return !value.contains { "({".contains($0) } && value == Self.unwrapped(rewrite(after, side: .head))
    }

    private func root(of token: Substring, side: Side) -> Root {
        guard var binding = binding(token, side: side) else {
            return .named(String(token))
        }
        let bindings = side == .base ? base : head
        var seen: Set<Int> = []
        while seen.insert(binding.id).inserted, let form = binding.inlineForm {
            let source = Self.unwrapped(form)
            if let placeholder = PlaceholderSpelling(whole: source), placeholder.mutations == nil,
               let next = bindings[placeholder.id] {
                binding = next
            } else if parameters.contains(source) {
                return .named(source)
            } else {
                break
            }
        }
        return .local(binding.id)
    }

    /// `value` without what only takes it out of an optional: `try #require(value, "…")`, `try XCTUnwrap(value)`,
    /// `value!`.
    private static func unwrapped(_ text: String) -> String {
        var tokens = text.split(separator: " ")[...]
        if tokens.last == "!" {
            tokens.removeLast()
        }
        if tokens.first == "try" {
            tokens.removeFirst()
        }
        for opening in [["#", "require", "("], ["XCTUnwrap", "("]]
        where tokens.starts(with: opening.map { Substring($0) }) && tokens.last == ")" {
            let arguments = tokens.dropFirst(opening.count).dropLast()
            var depth = 0
            let end = arguments.firstIndex { token in
                depth += ["(", "[", "{"].contains(token) ? 1 : [")", "]", "}"].contains(token) ? -1 : 0
                return depth < 0 || (depth == 0 && token == ",")
            }
            // A bracket that closes before the end is the call's own: `#require(value).count`.
            if let end, arguments[end] != "," {
                return text
            }
            tokens = arguments[..<(end ?? arguments.endIndex)]
        }
        return tokens.joined(separator: " ")
    }

    private func binding(_ token: Substring, side: Side) -> LocalBindingFact? {
        // k in `⟨Pk⟩` or `⟨Pk~m⟩`.
        guard token.hasPrefix("⟨P"), token.hasSuffix("⟩"),
              let label = Int(token.dropFirst(2).prefix(while: \.isNumber)) else {
            return nil
        }
        return pair(labelled: label).map { side == .base ? $0.base : $0.head }
    }
}
