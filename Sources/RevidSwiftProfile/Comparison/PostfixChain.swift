/// D12: whether a canonical text is one postfix chain (a primary followed only by member
/// accesses, calls, subscripts, trailing closures, `?` and `!`), such as
/// `lint ( "x" ) . issues . first ?`. A primary may be a literal, a negative number (`- 1`)
/// or a type name with generic arguments (`Set < Int >`). An inlined definition of that shape needs no
/// parentheses: `(lint(x)).issues` and `lint(x).issues` are the same expression, so extracting
/// a local from a subject reads the same as the subject. Anything else (an operator, `as`, a
/// ternary) is parenthesised by ``LocalBindingPairing`` unless it fills a whole operand.
enum PostfixChain {
    private enum State {
        /// Expecting a primary: an identifier, a placeholder, a literal, a group.
        case start
        /// After a prefix `-`: expecting a number.
        case afterMinus
        /// After `#`: expecting a macro name.
        case afterPound
        /// After `.`: expecting a member name.
        case afterDot
        /// After a complete primary or postfix.
        case afterPrimary
    }

    private static let opening: Set<String> = ["(", "[", "{"]
    private static let closing: Set<String> = [")", "]", "}"]

    static func matches(_ text: String) -> Bool {
        let tokens = text.split(separator: " ").map(String.init)
        var state = State.start
        var depth = 0
        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            index += 1
            if depth > 0 {
                depth += opening.contains(token) ? 1 : 0
                depth -= closing.contains(token) ? 1 : 0
                if depth == 0 {
                    state = .afterPrimary
                }
                continue
            }
            if state == .afterPrimary, token == "<", let end = genericArgumentsEnd(tokens, from: index) {
                index = end
                continue
            }
            if state == .start, token.allSatisfy({ $0 == "\"" }) {
                // A string literal: its content runs to the next lone quote token.
                guard let close = tokens[index...].firstIndex(of: token) else {
                    return false
                }
                index = close + 1
                state = .afterPrimary
                continue
            }
            guard let next = transition(from: state, on: token) else {
                return false
            }
            if opening.contains(token) {
                depth = 1
            }
            state = next
        }
        return depth == 0 && state == .afterPrimary
    }

    private static func transition(from state: State, on token: String) -> State? {
        switch (state, token) {
        case (.start, _) where opening.contains(token), (.afterPrimary, _) where opening.contains(token):
            return .afterPrimary

        case (.start, "."), (.afterPrimary, "."):
            return .afterDot

        case (.afterPrimary, "?"), (.afterPrimary, "!"):
            return .afterPrimary

        case (.start, "#"):
            return .afterPound

        case (.start, "-"):
            return .afterMinus

        case (.afterMinus, _):
            return isNumber(token) ? .afterPrimary : nil

        case (.start, _), (.afterDot, _), (.afterPound, _):
            return isName(token) || isLiteral(token) ? .afterPrimary : nil

        default:
            return nil
        }
    }

    /// The index after the `>` closing a generic argument list that starts after `tokens[start - 1]`
    /// (`<`), when the list holds only type names (capitalised), `.`, `,`, `?`, `!`, `[`, `]`, `:`
    /// and nested lists, and is followed by `(`, `.` or the end.
    private static func genericArgumentsEnd(_ tokens: [String], from start: Int) -> Int? {
        var depth = 1
        var index = start
        let punctuation: Set<String> = [".", ",", "?", "!", "[", "]", ":"]
        while index < tokens.count {
            let token = tokens[index]
            index += 1
            if token == "<" {
                depth += 1
            } else if token == ">" {
                depth -= 1
                if depth == 0 {
                    let next = index < tokens.count ? tokens[index] : nil
                    return next == nil || next == "(" || next == "." ? index : nil
                }
            } else if !punctuation.contains(token), token.first?.isUppercase != true {
                return nil
            }
        }
        return nil
    }

    /// An identifier, `$0`, a closure parameter (`$1.0`, `$^1.0`), a backticked name, a
    /// placeholder or the literal mask.
    private static func isName(_ token: String) -> Bool {
        if token == LocalBindingTable.literalPlaceholder || (token.hasPrefix("⟨") && token.hasSuffix("⟩")) {
            return true
        }
        if token.hasPrefix("`"), token.hasSuffix("`"), token.count > 2 {
            return true
        }
        if token.hasPrefix("$"), token.count > 1 {
            return true
        }
        guard let first = token.first, first.isLetter || first == "_" else {
            return false
        }
        return token.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "$" }
    }

    /// A canonical number (`5`, `0.5`, `1e-05`).
    private static func isNumber(_ token: String) -> Bool {
        token.first?.isNumber == true && Double(token) != nil
    }

    /// A canonical number literal as a primary (a string literal is read by ``matches(_:)``).
    private static func isLiteral(_ token: String) -> Bool {
        isNumber(token)
    }
}
