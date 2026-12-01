import SwiftParser
import SwiftSyntax

/// SW-9, D19: what of a manifest decides whether a hybrid workspace can be built, read from
/// its syntax (never run): the tools version, the `Package(...)` arguments every target
/// inherits, each target call's tokens (trivia stripped) and every token outside the call.
struct ManifestDigest: Hashable, Sendable {
    /// `Package(...)` arguments that do not reach a test target's build: they are not compared.
    static let ignoredPackageArguments: Set<String> = ["name", "products", "dependencies", "targets"]
    /// Identifiers that make a manifest's result depend on more than its text.
    static let dynamicIdentifiers: Set<String> = ["FileManager", "ProcessInfo", "Context"]

    var toolsVersion: String
    /// The manifest is static (D19) and reads nothing but its own text.
    var isStatic: Bool
    /// E86: the manifest names a file-reading API (``FileReadFinder``).
    var readsFiles: Bool
    /// Compared `Package(...)` arguments by label, as token text.
    var packageArguments: [String: String]
    /// Each target call by name, canonical: `path:` left out (roots are compared from the
    /// layout) and `plugins: []` dropped.
    var targets: [String: String]
    /// Tokens outside the `Package(...)` call.
    var outside: String

    init(_ manifest: String) {
        toolsVersion = Self.toolsVersion(manifest)
        let tree = Parser.parse(source: manifest)
        let finder = PackageCallFinder(viewMode: .sourceAccurate)
        finder.walk(tree)
        let call = finder.packageCalls.count == 1 ? finder.packageCalls.first : nil
        let tokens = Self.canonical(Array(tree.tokens(viewMode: .sourceAccurate)))
        let identifiers = tree.tokens(viewMode: .sourceAccurate).compactMap { token -> String? in
            if case .identifier(let name) = token.tokenKind { return name.filter { $0 != "`" } }
            return nil
        }
        isStatic = ManifestReader.read(manifest) != nil && Self.dynamicIdentifiers.isDisjoint(with: identifiers)
        readsFiles = FileReadFinder.readsFiles(tree)
        var arguments: [String: String] = [:]
        var calls: [String: String] = [:]
        for argument in call?.arguments ?? [] {
            let label = argument.label?.text ?? "_"
            if label == "targets", let array = argument.expression.as(ArrayExprSyntax.self) {
                for element in array.elements {
                    if let (name, text) = Self.target(element.expression) {
                        calls[name] = text
                    }
                }
            } else if !Self.ignoredPackageArguments.contains(label) {
                arguments[label] = Self.text(argument.expression)
            }
        }
        packageArguments = arguments
        targets = calls
        if let call {
            let range = call.position..<call.endPosition
            outside = Self.canonical(tree.tokens(viewMode: .sourceAccurate).filter { !range.contains($0.position) })
                .joined(separator: " ")
        } else {
            outside = tokens.joined(separator: " ")
        }
    }

    /// The first line's `swift-tools-version`, without spaces and trailing `.0` components.
    static func toolsVersion(_ manifest: String) -> String {
        let first = String(manifest.prefix { !$0.isNewline })
        guard let colon = first.firstIndex(of: ":") else {
            return ""
        }
        var version = first[first.index(after: colon)...].filter { !$0.isWhitespace }
        if let semicolon = version.firstIndex(of: ";") {
            version = String(version[..<semicolon])
        }
        while version.hasSuffix(".0"), version.count(where: { $0 == "." }) > 1 {
            version.removeLast(2)
        }
        return String(version)
    }

    private static func target(_ expression: ExprSyntax) -> (String, String)? {
        guard let call = expression.as(FunctionCallExprSyntax.self),
              let nameArgument = call.arguments.first(where: { $0.label?.text == "name" }),
              let literal = nameArgument.expression.as(StringLiteralExprSyntax.self),
              let name = literal.representedLiteralValue else {
            return nil
        }
        let parts = call.arguments.compactMap { argument -> String? in
            let label = argument.label?.text ?? "_"
            if label == "path" {
                return nil
            }
            if label == "plugins", argument.expression.as(ArrayExprSyntax.self)?.elements.isEmpty == true {
                return nil
            }
            return label + ":" + text(argument.expression)
        }
        // `.testTarget`, `Target.testTarget` and `PackageDescription.Target.testTarget` are one call.
        let member = call.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
        let called = member.map { "." + $0 } ?? text(call.calledExpression)
        return (name, called + "(" + parts.joined(separator: ",") + ")")
    }

    private static func text(_ node: some SyntaxProtocol) -> String {
        canonical(Array(node.tokens(viewMode: .sourceAccurate))).joined(separator: " ")
    }

    /// Token texts without formatting-only tokens: a comma before `]` or `)` (a trailing comma).
    static func canonical(_ tokens: [TokenSyntax]) -> [String] {
        tokens.indices.compactMap { index in
            let token = tokens[index]
            if token.tokenKind == .comma, index + 1 < tokens.count,
               [.rightSquare, .rightParen].contains(tokens[index + 1].tokenKind) {
                return nil
            }
            return token.text
        }
    }
}
