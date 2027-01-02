/// E152: what the text of a check, as the runner writes it, says about the lines below it.
enum CheckText {
    /// Whether `check` has `expression` as one of its own: not in a text, not inside a longer name, not as a member of
    /// something else (`.count`), and not as an argument's label (`count:`).
    static func isPart(_ expression: String, of check: String) -> Bool {
        let text = Array(check)
        let part = Array(expression)
        guard !part.isEmpty, part.count <= text.count else {
            return false
        }
        let isQuoted = insideStrings(text)
        return (0...(text.count - part.count)).contains { start in
            guard !isQuoted[start], text[start...].starts(with: part) else {
                return false
            }
            let before = start > 0 ? text[start - 1] : " "
            let after = start + part.count < text.count ? text[start + part.count] : " "
            return !isNamePart(before) && before != "." && !isNamePart(after) && after != ":"
        }
    }

    /// The names before a colon in `value`: the members of a structured one, `name` in `User(name: "Ann")`.
    static func labels(in value: String) -> Set<String> {
        let text = Array(value)
        let isQuoted = insideStrings(text)
        var labels: Set<String> = []
        for index in text.indices where text[index] == ":" && !isQuoted[index] {
            let name = text[..<index].reversed().prefix(while: isNamePart)
            if !name.isEmpty {
                labels.insert(String(name.reversed()))
            }
        }
        return labels
    }

    /// For each character, whether it is within a string literal; the opening quote is not.
    private static func insideStrings(_ text: [Character]) -> [Bool] {
        var isInside = false
        var isEscaped = false
        return text.map { character in
            let was = isInside
            if isEscaped {
                isEscaped = false
            } else if character == "\\" {
                isEscaped = isInside
            } else if character == "\"" {
                isInside.toggle()
            }
            return was
        }
    }

    private static func isNamePart(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }
}
