import SwiftParser
import SwiftSyntax

/// SW-12, E130: which methods shaped like a test (``TestSyntax/hasXCTestMethodShape(_:)``) XCTest runs. It finds them
/// through the Objective-C runtime, so one that Swift doesn't show there isn't a test, and it takes only those that
/// return nothing. Measured on Swift 6.4.4 and macOS.
enum XCTestDiscovery {
    /// Whether XCTest runs `node`, a method of a test class or of `container`, an extension of one.
    static func runs(_ node: FunctionDeclSyntax, in container: ExtensionDeclSyntax?, index: ModuleTypeIndex) -> Bool {
        let effects = node.signature.effectSpecifiers
        // Objective-C reads a plain `Never` as `void`, but has no way to show one that also throws or waits.
        let nothing: Set<String> = effects == nil ? ["", "Void", "Never"] : ["", "Void"]
        return isShown(node, in: container)
            && (node.signature.returnClause.map { stands(tokens($0.type), for: nothing, index: index) } ?? true)
            && (effects?.throwsClause?.type.map { stands(tokens($0), for: ["Error"], index: index) } ?? true)
    }

    // MARK: Access

    /// Whether the Objective-C runtime has the method, under a name that starts with `test`: `XCTestCase` is
    /// `@objcMembers`, which leaves out what only the file sees. An override has the access of its class there.
    private static func isShown(_ node: FunctionDeclSyntax, in container: ExtensionDeclSyntax?) -> Bool {
        if let shown = objcAttribute(in: node.attributes) {
            guard case .objCName(let pieces) = shown.arguments, let name = pieces.first?.name else {
                return true
            }
            return name.text.hasPrefix("test")
        }
        if isNonObjC(node.attributes) {
            return false
        }
        if objcAttribute(in: container?.attributes) != nil || node.modifiers.contains(where: isOverride) {
            return true
        }
        let hasOwnAccess = node.modifiers.contains { accessLevels.contains($0.name.text) }
        let access = hasOwnAccess ? node.modifiers : container?.modifiers
        return !isNonObjC(container?.attributes) && access.map(TestSyntax.isFilePrivate) != true
    }

    private static let accessLevels: Set<String> = ["private", "fileprivate", "internal", "package", "public", "open"]

    private static func isOverride(_ modifier: DeclModifierSyntax) -> Bool {
        modifier.name.tokenKind == .keyword(.override)
    }

    private static func isNonObjC(_ attributes: AttributeListSyntax?) -> Bool {
        attributes.flatMap { TestSyntax.attribute(named: ["nonobjc"], in: $0) } != nil
    }

    /// `@objc`, also in an `#if` among the attributes: when it may be there, the method stays a test.
    private static func objcAttribute(in attributes: AttributeListSyntax?) -> AttributeSyntax? {
        guard let attributes else {
            return nil
        }
        if let found = TestSyntax.attribute(named: ["objc"], in: attributes) {
            return found
        }
        return attributes.lazy
            .compactMap { $0.as(IfConfigDeclSyntax.self) }
            .flatMap(\.clauses)
            .compactMap { objcAttribute(in: $0.elements?.as(AttributeListSyntax.self)) }
            .first
    }

    // MARK: Types

    private static func tokens(_ type: some SyntaxProtocol) -> [String] {
        type.tokens(viewMode: .sourceAccurate).filter { $0.tokenKind != .endOfFile }.map(\.text)
    }

    /// Whether the type spelled `spelling` is one of the standard library's `names`, `""` being the empty tuple: by
    /// itself, in parentheses, after `any`, or through typealiases of the target. Those of another module aren't
    /// followed. `depth` ends a circle of aliases.
    private static func stands(
        _ spelling: [String], for names: Set<String>, index: ModuleTypeIndex, depth: Int = 8
    ) -> Bool {
        let path = pathOnly(spelling)
        // `(Int, Int)`, `Void?` and `() -> Void` are no names.
        guard path.enumerated().allSatisfy({ ($0.offset % 2 == 1) == separators.contains($0.element) }) else {
            return false
        }
        let last = path.last ?? ""
        if names.contains(last), path.count <= 1 || (path.count == 3 && path[0] == "Swift") {
            return true
        }
        guard depth > 0, !last.isEmpty else {
            return false
        }
        return index.aliasedTexts(named: last).contains { text in
            stands(tokens(Parser.parse(source: text)), for: names, index: index, depth: depth - 1)
        }
    }

    private static let separators: Set<String> = [".", "::"]

    /// `spelling` without the parentheses around it, `any`, and the arguments of a generic typealias.
    private static func pathOnly(_ spelling: [String]) -> [String] {
        var rest = spelling[...]
        while true {
            if rest.first == "any" {
                rest = rest.dropFirst()
            } else if rest.first == "(", closing(in: rest) == rest.indices.last {
                rest = rest.dropFirst().dropLast()
            } else {
                break
            }
        }
        if rest.last == ">", let start = rest.firstIndex(of: "<") {
            rest = rest[..<start]
        }
        return Array(rest)
    }

    /// Where the parenthesis that `spelling` starts with ends.
    private static func closing(in spelling: ArraySlice<String>) -> Int? {
        var depth = 0
        return spelling.indices.first { index in
            depth += spelling[index] == "(" ? 1 : spelling[index] == ")" ? -1 : 0
            return depth == 0
        }
    }
}
