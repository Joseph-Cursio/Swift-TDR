import SwiftParser
import SwiftSyntax

/// D12, D13: the canonical text of expected values, input literals, assertion subjects,
/// `arguments:` collections and opaque assertion text.
///
/// Tokens joined by single spaces, like ``BodyHasher/normalisedText(_:)``, except:
/// - integer and float literals are written as their value (`1_000` = `1000`, `0xFF` = `255`,
///   `1e-2` = `0.01`, `5.0` = `5`);
/// - a string literal without interpolation is written by content, so raw `#"…"#` delimiters,
///   multi-line quotes and escape spellings do not matter;
/// - a trailing comma before `]` (array and dictionary literals) or `)` (argument lists and
///   tuples) is dropped;
/// - with `locals`, a use of a test body's local reads as its placeholder `⟨id⟩`
///   (``LocalBindingTable``, D12), inside string interpolations too; a closure's signature is
///   left out, a closure parameter reads `$depth.index` and a local declared inside the text
///   reads `local`; a closure inside the text whose body is `let` locals followed by one
///   expression reads as that expression with the locals inlined, and a lone `return` in a
///   closure body is left out (``ClosureLocalInlining``);
/// - with `dropsEffects`, `try`, `try?`, `try!` and `await` are left out (an assertion's
///   subject: D12 does not count `try?` inside an assertion's own arguments).
enum CanonicalText {
    private static let escapes: [Unicode.Scalar: String] = [
        "\\": "\\\\", "\"": "\\\"", "\n": "\\n", "\r": "\\r", "\t": "\\t",
    ]

    static func of(
        _ node: some SyntaxProtocol,
        locals: LocalBindingTable? = nil,
        dropsEffects: Bool = false
    ) -> String {
        pieces(node, locals: locals, dropsEffects: dropsEffects, abstractsLiterals: false).joined(separator: " ")
    }

    /// D12: an assertion's subject: each operand's nodes canonical, with `try` / `await` left
    /// out, literal values kept (or masked, with `abstractsLiterals`) and locals as placeholders; operands joined by
    /// ` , `.
    static func subject(
        _ operands: [[Syntax]], locals: LocalBindingTable?, abstractsLiterals: Bool = false
    ) -> String {
        var all: [String] = []
        for (index, nodes) in operands.enumerated() {
            if index > 0 {
                all.append(",")
            }
            for node in nodes {
                all += pieces(node, locals: locals, dropsEffects: true, abstractsLiterals: abstractsLiterals)
            }
        }
        return all.joined(separator: " ")
    }

    /// D12: a local's pairing definition: the canonical text of its initializer (or loop
    /// sequence) with `try` / `await` left out, literals written as
    /// ``LocalBindingTable/literalPlaceholder`` (the literal segments of an interpolated string
    /// too, its interpolations kept) and other locals as placeholders.
    static func definition(_ node: some SyntaxProtocol, locals: LocalBindingTable) -> String {
        pieces(node, locals: locals, dropsEffects: true, abstractsLiterals: true).joined(separator: " ")
    }

    /// D12: a local's inline form: its pairing definition with literal values kept, so it reads
    /// like the same expression in a subject.
    static func inlineForm(_ node: some SyntaxProtocol, locals: LocalBindingTable) -> String {
        pieces(node, locals: locals, dropsEffects: true, abstractsLiterals: false).joined(separator: " ")
    }

    /// D12: a nested function's definition (with `abstractsLiterals`) or inline form: `func`, then
    /// its canonical generic clause, signature, `where` clause and body, without its name.
    /// Its parameters read `local` where declared and `fparam#depth.index` where used.
    static func function(
        _ declaration: FunctionDeclSyntax,
        locals: LocalBindingTable,
        abstractsLiterals: Bool
    ) -> String {
        let parts: [Syntax?] = [
            declaration.genericParameterClause.map(Syntax.init),
            Syntax(declaration.signature),
            declaration.genericWhereClause.map(Syntax.init),
            declaration.body.map(Syntax.init),
        ]
        let texts = parts.compactMap(\.self).flatMap { part in
            pieces(part, locals: locals, dropsEffects: true, abstractsLiterals: abstractsLiterals)
        }
        return (["func"] + texts).joined(separator: " ")
    }

    /// D12: one mutation of the binding at `binding` (an index into `locals`): the canonical text
    /// of `node` (the assignment, or the call) with `try` / `await` left out and the binding
    /// itself written `⟨self⟩`; literals masked with `abstractsLiterals`.
    static func mutation(
        _ node: Syntax,
        of binding: Int,
        locals: LocalBindingTable,
        abstractsLiterals: Bool
    ) -> String {
        pieces(node, locals: locals, dropsEffects: true, abstractsLiterals: abstractsLiterals, selfBinding: binding)
            .joined(separator: " ")
    }

    /// D12: the text of one expected operand made of `nodes` (one expression, or the
    /// elements of an unfolded `"a" + "b"`). A concatenation of string literals without
    /// interpolation is one string literal. Locals in interpolations read as placeholders.
    static func expected(_ nodes: [ExprSyntax], locals: LocalBindingTable? = nil) -> String {
        let elements = nodes.count == 1 ? concatenationElements(nodes[0]) ?? nodes : nodes
        if let value = concatenatedValue(elements) {
            return quoted(value)
        }
        return nodes.map { of($0, locals: locals) }.joined(separator: " ")
    }

    /// D12: `nodes` (or the single sequence or parenthesised sequence in it) are string
    /// literals joined only by `+`.
    static func isStringConcatenation(_ nodes: [ExprSyntax]) -> Bool {
        let elements = nodes.count == 1 ? concatenationElements(nodes[0]) ?? nodes : nodes
        guard elements.count >= 3, elements.count.isMultiple(of: 2) == false else {
            return false
        }
        return elements.enumerated().allSatisfy { offset, element in
            offset.isMultiple(of: 2)
                ? element.is(StringLiteralExprSyntax.self)
                : element.as(BinaryOperatorExprSyntax.self)?.operator.text == "+"
        }
    }

    /// `" text "`: the content escaped (backslash, quote, control characters) between quotes,
    /// spaced like normalised token text.
    static func quoted(_ value: String) -> String {
        var escaped = ""
        for scalar in value.unicodeScalars {
            if let escape = escapes[scalar] {
                escaped += escape
            } else if scalar.value < 0x20 || scalar.value == 0x7F {
                escaped += "\\u{\(String(scalar.value, radix: 16))}"
            } else {
                escaped.unicodeScalars.append(scalar)
            }
        }
        return "\" \(escaped) \""
    }

    // MARK: Private

    /// How one canonical text is written: the root it is relative to and its options.
    private struct Writing {
        var locals: LocalBindingTable?
        var root: Syntax
        var dropsEffects: Bool
        var abstractsLiterals: Bool
        /// D12: in a mutation's text, the binding it mutates (written `⟨self⟩`).
        var selfBinding: Int?
        /// D12: the locals of closures inside the root that are inlined.
        var inlining = ClosureLocalInlining()
    }

    private static func pieces(
        _ node: some SyntaxProtocol,
        locals: LocalBindingTable?,
        dropsEffects: Bool,
        abstractsLiterals: Bool,
        selfBinding: Int? = nil
    ) -> [String] {
        var writing = Writing(
            locals: locals,
            root: Syntax(node),
            dropsEffects: dropsEffects,
            abstractsLiterals: abstractsLiterals,
            selfBinding: selfBinding
        )
        if let locals {
            writing.inlining = ClosureLocalInlining(in: node, locals: locals)
        }
        return pieces(node, writing: writing)
    }

    private static func pieces(_ node: some SyntaxProtocol, writing: Writing) -> [String] {
        var pieces: [String] = []
        var skipThrough: SyntaxIdentifier?
        for token in node.tokens(viewMode: .sourceAccurate) {
            if let last = skipThrough {
                if token.id == last {
                    skipThrough = nil
                }
                continue
            }
            if let last = writing.inlining.skip(token, writing: Syntax(node)) {
                skipThrough = last == token.id ? nil : last
                continue
            }
            if let (piece, last) = span(
                startingAt: token,
                hasLocals: writing.locals != nil,
                abstractsLiterals: writing.abstractsLiterals
            ) {
                if let piece {
                    pieces.append(piece)
                }
                skipThrough = last.id == token.id ? nil : last.id
                continue
            }
            if writing.dropsEffects, isEffectToken(token) {
                continue
            }
            if let locals = writing.locals, let local = localPieces(for: token, locals: locals, writing: writing) {
                pieces += local
                continue
            }
            if let piece = canonical(token, abstractsLiterals: writing.abstractsLiterals) {
                pieces.append(piece)
            }
        }
        return pieces
    }

    /// How `token` reads when it refers to a local, a closure or function parameter, or a nested
    /// function's own name; an inlined closure local reads as its value. `nil` otherwise.
    private static func localPieces(for token: TokenSyntax, locals: LocalBindingTable, writing: Writing) -> [String]? {
        if let local = locals.uses[token.id], let value = writing.inlining.values[local] {
            let inlined = pieces(value, writing: writing)
            return ClosureLocalInlining.needsParentheses(around: value, at: token) ? ["("] + inlined + [")"] : inlined
        }
        if let binding = writing.selfBinding, locals.uses[token.id] == binding {
            return [LocalBindingTable.selfPlaceholder]
        }
        let text = locals.closureParameterText(for: token, root: writing.root)
            ?? locals.functionParameterText(for: token, root: writing.root)
            ?? locals.selfReferenceText(for: token, root: writing.root)
            ?? locals.declarationText(for: token)
            ?? locals.useText(for: token, root: writing.root)
        return text.map { [$0] }
    }

    private static func canonical(_ token: TokenSyntax, abstractsLiterals: Bool) -> String? {
        if abstractsLiterals, isLiteralToken(token) || token.tokenKind.isStringSegment {
            return LocalBindingTable.literalPlaceholder
        }
        switch token.tokenKind {
        case .integerLiteral:
            if let value = token.parent?.as(IntegerLiteralExprSyntax.self)?.representedLiteralValue {
                return String(value)
            }
            return token.text.replacing("_", with: "").lowercased()

        case .floatLiteral:
            if let value = token.parent?.as(FloatLiteralExprSyntax.self)?.representedLiteralValue, value.isFinite {
                return numberText(value)
            }
            return token.text.replacing("_", with: "").lowercased()

        case .rawStringPoundDelimiter:
            return nil

        case .comma:
            let next = token.nextToken(viewMode: .sourceAccurate)?.tokenKind
            return next == .rightSquare || next == .rightParen ? nil : token.text

        default:
            return token.text
        }
    }

    /// D12: `5.0` reads `5`, so integer and float literals of equal value are equal; other
    /// values keep their shortest round-trip spelling.
    private static func numberText(_ value: Double) -> String {
        let exactIntegerLimit = 9_007_199_254_740_992.0 // 2^53
        if value == value.rounded(), abs(value) < exactIntegerLimit {
            return String(Int(value))
        }
        return value.description
    }

    /// An integer, float, boolean or `nil` literal token. A tuple index (`pair.0`) is a member
    /// name, not a literal (D12).
    private static func isLiteralToken(_ token: TokenSyntax) -> Bool {
        switch token.tokenKind {
        case .integerLiteral:
            return token.parent?.is(IntegerLiteralExprSyntax.self) == true

        case .floatLiteral:
            return token.parent?.is(FloatLiteralExprSyntax.self) == true

        case .keyword(.true), .keyword(.false):
            return token.parent?.is(BooleanLiteralExprSyntax.self) == true

        case .keyword(.nil):
            return token.parent?.is(NilLiteralExprSyntax.self) == true

        default:
            return false
        }
    }

    /// `try`, its `?` / `!`, or `await`.
    private static func isEffectToken(_ token: TokenSyntax) -> Bool {
        token.parent?.is(TryExprSyntax.self) == true || token.parent?.is(AwaitExprSyntax.self) == true
    }

    private static func concatenationElements(_ expression: ExprSyntax) -> [ExprSyntax]? {
        SyntaxQueries.unwrapParentheses(expression).as(SequenceExprSyntax.self).map { Array($0.elements) }
    }

    private static func concatenatedValue(_ elements: [ExprSyntax]) -> String? {
        guard isStringConcatenation(elements) else {
            return nil
        }
        var value = ""
        for element in elements.enumerated() where element.offset.isMultiple(of: 2) {
            guard let part = element.element.as(StringLiteralExprSyntax.self)?.representedLiteralValue else {
                return nil
            }
            value += part
        }
        return value
    }
}

private extension TokenKind {
    /// The text of a string literal between its interpolations.
    var isStringSegment: Bool {
        if case .stringSegment = self {
            return true
        }
        return false
    }
}
