import SwiftParser
import SwiftSyntax

/// E129: whether two texts of a Swift file are the same code. Read with SwiftSyntax and never compiled (NFR-8).
enum SwiftCode {
    /// Whether `base` and `head` have the same tokens, and differ only in comments and in how much space there is. Text
    /// that starts or stops being a comment changes the tokens. `false` when either has a syntax error, such as a `/*`
    /// that nothing ends: it doesn't compile, whatever else it says.
    static func isSame(_ base: String, _ head: String) -> Bool {
        guard let old = signature(of: base), let new = signature(of: head) else {
            return false
        }
        return old == new
    }

    /// What separates two tokens. A comment is a space to the compiler, or a line break when it holds one. Swift reads
    /// `a -b` and `a - b` differently, and a line break can end a statement, so which of the three it is counts.
    private enum Gap: UInt8 {
        case nothing, space, lineBreak
    }

    /// Never part of UTF-8, so no text of a token can hold it.
    private static let separator: UInt8 = 0xFF

    /// Every token's bytes and the gap before it. Bytes, since two `String`s that Unicode calls equal can differ in a
    /// literal. The file's edges count as line breaks, whatever is there. `nil` for a syntax error.
    private static func signature(of source: String) -> [UInt8]? {
        let tree = Parser.parse(source: source)
        guard !tree.hasError else {
            return nil
        }
        var bytes: [UInt8] = []
        var trailing = Trivia(pieces: [])
        var last: TokenKind?
        for token in tree.tokens(viewMode: .sourceAccurate) {
            let between = trailing + token.leadingTrivia
            let isFree = last.map(opens) ?? true || closes(token.tokenKind)
            bytes.append(separator)
            bytes.append((isFree ? Gap.lineBreak : gap(between)).rawValue)
            // What the parser skips but isn't a comment or space can count: a `\` at the end of a line in a string
            // literal, or text it couldn't read.
            for piece in between where !isCommentOrSpace(piece) {
                bytes += Trivia(pieces: [piece]).description.utf8
                bytes.append(separator)
            }
            bytes += token.text.utf8
            trailing = token.trailingTrivia
            last = token.tokenKind
        }
        return bytes
    }

    /// Swift reads what follows these the same with or without space, an operator too.
    private static func opens(_ kind: TokenKind) -> Bool {
        switch kind {
        case .leftParen, .leftSquare, .leftBrace, .comma, .semicolon:
            true

        default:
            false
        }
    }

    /// And what comes before these.
    private static func closes(_ kind: TokenKind) -> Bool {
        switch kind {
        case .rightParen, .rightSquare, .rightBrace, .comma, .semicolon, .endOfFile:
            true

        default:
            false
        }
    }

    private static func gap(_ trivia: Trivia) -> Gap {
        let text = trivia.description.utf8
        if text.isEmpty {
            return .nothing
        }
        return text.contains { $0 == UInt8(ascii: "\n") || $0 == UInt8(ascii: "\r") } ? .lineBreak : .space
    }

    private static func isCommentOrSpace(_ piece: TriviaPiece) -> Bool {
        switch piece {
        case .backslashes, .pounds, .unexpectedText:
            false

        default:
            true
        }
    }
}
