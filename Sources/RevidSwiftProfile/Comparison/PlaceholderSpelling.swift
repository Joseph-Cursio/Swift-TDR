/// D12: how a local's placeholder is spelled in canonical text, and the text operations
/// ``LocalBindingPairing`` needs around it.
///
/// A placeholder is `⟨id⟩`, with `~m` when the use comes after only `m` of the binding's
/// mutations and `@k` when the use sits inside `k` closures of the text: `⟨3⟩`, `⟨3@1⟩`, `⟨3~0⟩`,
/// `⟨3~0@1⟩`.
struct PlaceholderSpelling: Equatable {
    /// The binding id.
    var id: Int
    /// The closures between the use and the text root.
    var closures: Int
    /// How many of the binding's mutations come before the use; `nil` for all of them.
    var mutations: Int?

    /// The parts of a placeholder's content (the text between `⟨` and `⟩`), or `nil` when it is
    /// not a local's placeholder.
    init?(content: Substring) {
        let parts = content.split(separator: "@", omittingEmptySubsequences: false)
        let idParts = parts[0].split(separator: "~", omittingEmptySubsequences: false)
        guard let number = Int(idParts[0]), idParts.count <= 2, parts.count <= 2 else {
            return nil
        }
        id = number
        if idParts.count == 2 {
            guard let count = Int(idParts[1]) else {
                return nil
            }
            mutations = count
        }
        if parts.count == 2 {
            guard let count = Int(parts[1]) else {
                return nil
            }
            closures = count
        } else {
            closures = 0
        }
    }

    /// The parts of `text` when it is exactly one placeholder.
    init?(whole text: String) {
        guard text.hasPrefix("⟨"), text.hasSuffix("⟩") else {
            return nil
        }
        self.init(content: text.dropFirst().dropLast())
    }

    /// Every placeholder of a local in `text`, in order, with its spelling.
    static func placeholders(in text: String) -> [(spelling: String, placeholder: Self)] {
        text.split(separator: "⟨").compactMap { part in
            part.firstIndex(of: "⟩").flatMap { close in
                Self(content: part[..<close]).map { ("⟨" + part[...close], $0) }
            }
        }
    }

    /// The binding id when `text` is exactly one placeholder outside any closure, used after all
    /// of the binding's mutations (`⟨3⟩`).
    static func loneID(_ text: String) -> Int? {
        guard text.hasPrefix("⟨"), text.hasSuffix("⟩") else {
            return nil
        }
        return Int(text.dropFirst().dropLast())
    }

    /// D12: `text` with every relative closure parameter `$d.i` written `$(d+k).i`, for an inlined
    /// form placed inside `k` closures. Absolute parameters (`$^d.i`) are left alone.
    static func shiftingClosureParameters(_ text: String, by closures: Int) -> String {
        guard closures > 0, text.contains("$") else {
            return text
        }
        let tokens = text.split(separator: " ", omittingEmptySubsequences: false)
        return tokens.map { shifted($0, by: closures) }.joined(separator: " ")
    }

    static func lastToken(of text: Substring) -> String? {
        text.split(separator: " ").last.map(String.init)
    }

    static func firstToken(of text: Substring) -> String? {
        text.split(separator: " ").first.map(String.init)
    }

    /// `token` shifted by `closures` when it is a relative closure parameter `$d.i`.
    private static func shifted(_ token: Substring, by closures: Int) -> String {
        guard token.hasPrefix("$"), let dot = token.firstIndex(of: "."),
              let depth = Int(token[token.index(after: token.startIndex)..<dot]),
              Int(token[token.index(after: dot)...]) != nil else {
            return String(token)
        }
        return "$\(depth + closures)" + token[dot...]
    }
}
