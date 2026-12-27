import SwiftParser
import SwiftSyntax

/// D19: reads the targets of a `Package.swift` from its syntax tree. The manifest is parsed,
/// never run (NFR-8).
///
/// The read is *static* only when the manifest has exactly one `Package(...)` call whose
/// `targets:` argument is an array literal of `.target` / `.testTarget` /
/// `.executableTarget` / `.macro` / `.plugin` / `.systemLibrary` / `.binaryTarget` calls,
/// each with string literals for `name:` and `path:`, an array of string literals for
/// `exclude:`, and `dependencies:` entries that are string literals, `.target(name: "…")`,
/// `.byName(name: "…")` or `.product(…)`, and `resources:` entries that are `.copy("…")` or
/// `.process("…")` with a string literal. No `sources:` argument, no syntax errors, and no
/// other reference to a package's `.targets` (such as `package.targets.removeAll()`), except
/// (E85) a settings loop (``SettingsLoop``) and a top-level `<package>.targets.append(…)` /
/// `append(contentsOf: […])` whose targets pass the same checks; target names stay unique.
///
/// `products:` is read too, for SW-10: each product's `targets:` string literals. Products
/// are not static (`productTargets` is `nil`) when an entry is anything else, or when the
/// manifest touches a package's `.products` member anywhere.
enum ManifestReader {
    /// The declared targets and product targets, or `nil` when the manifest is not static.
    static func read(_ manifest: String) -> DeclaredManifest? {
        let tree = Parser.parse(source: manifest)
        guard !tree.hasError else { return nil }
        let finder = PackageCallFinder(viewMode: .sourceAccurate)
        finder.walk(tree)
        guard finder.packageCalls.count == 1, !finder.touchesTargetsMember, let call = finder.packageCalls.first else {
            return nil
        }
        var targets: [DeclaredTarget] = []
        var expressions: [ExprSyntax] = []
        if let targetsArgument = call.arguments.first(where: { $0.label?.text == "targets" }) {
            guard let array = targetsArgument.expression.as(ArrayExprSyntax.self) else { return nil }
            expressions = array.elements.map(\.expression)
        }
        for expression in expressions + finder.appendedTargets {
            guard let target = declaredTarget(expression) else { return nil }
            targets.append(target)
        }
        guard Set(targets.map(\.name)).count == targets.count else { return nil }
        let productsArgument = call.arguments.first { $0.label?.text == "products" }
        let products = finder.touchesProductsMember
            ? nil
            : productsArgument.map { productTargets($0.expression) } ?? []
        return DeclaredManifest(
            targets: targets, productTargets: products, toolsVersion: ManifestToolsVersion(manifest: manifest)
        )
    }

    /// Every target named by a product in a `products:` array; `nil` when an entry is not a
    /// product call with a `targets:` array of string literals.
    private static func productTargets(_ expression: ExprSyntax) -> Set<String>? {
        guard let array = expression.as(ArrayExprSyntax.self) else { return nil }
        var names: Set<String> = []
        for element in array.elements {
            guard let call = element.expression.as(FunctionCallExprSyntax.self),
                  call.calledExpression.is(MemberAccessExprSyntax.self),
                  let targetsArgument = call.arguments.first(where: { $0.label?.text == "targets" }),
                  let literals = stringLiterals(targetsArgument.expression) else {
                return nil
            }
            names.formUnion(literals)
        }
        return names
    }

    /// One element of the `targets:` array, or `nil` when it is not static.
    private static func declaredTarget(_ expression: ExprSyntax) -> DeclaredTarget? {
        guard let call = expression.as(FunctionCallExprSyntax.self),
              call.trailingClosure == nil,
              let member = call.calledExpression.as(MemberAccessExprSyntax.self),
              member.base == nil || isReference(member.base, to: "Target"),
              let declaration = DeclaredTarget.Declaration(rawValue: member.declName.baseName.text) else {
            return nil
        }
        var target = DeclaredTarget(name: "", declaration: declaration, path: nil, exclude: [], dependencies: [])
        for argument in call.arguments {
            guard read(argument, into: &target) else { return nil }
        }
        return target.name.isEmpty ? nil : target
    }

    /// Reads one argument of a target call into `target`; `false` when it is not static.
    /// Arguments other than `name:`, `path:`, `exclude:`, `dependencies:`, `resources:` and
    /// `sources:` are ignored: they do not decide which files belong to the target.
    private static func read(_ argument: LabeledExprSyntax, into target: inout DeclaredTarget) -> Bool {
        let expression = argument.expression
        switch argument.label?.text {
        case "name":
            target.name = stringLiteral(expression) ?? ""
            return !target.name.isEmpty

        case "path":
            target.path = stringLiteral(expression)
            return target.path != nil

        case "exclude":
            return assign(stringLiterals(expression), to: &target.exclude)

        case "dependencies":
            return assign(dependencyNames(expression), to: &target.dependencies)

        case "resources":
            return assign(resourcePaths(expression), to: &target.resources)

        case "sources":
            return false

        default:
            return true
        }
    }

    /// Stores `value` in `slot` when it is not `nil`; returns whether it did.
    private static func assign<Value>(_ value: Value?, to slot: inout Value) -> Bool {
        guard let value else { return false }
        slot = value
        return true
    }

    /// The package-internal target names in a `dependencies:` array; `nil` when an entry is
    /// not one of the static forms.
    private static func dependencyNames(_ expression: ExprSyntax) -> [String]? {
        guard let array = expression.as(ArrayExprSyntax.self) else { return nil }
        var names: [String] = []
        for element in array.elements {
            if let literal = stringLiteral(element.expression) {
                names.append(literal)
                continue
            }
            guard let call = element.expression.as(FunctionCallExprSyntax.self),
                  let member = call.calledExpression.as(MemberAccessExprSyntax.self),
                  member.base == nil || isReference(member.base, to: "Dependency") else {
                return nil
            }
            switch member.declName.baseName.text {
            case "product":
                continue

            case "target", "byName":
                guard let nameArgument = call.arguments.first(where: { $0.label?.text == "name" }),
                      let literal = stringLiteral(nameArgument.expression) else {
                    return nil
                }
                names.append(literal)

            default:
                return nil
            }
        }
        return names
    }

    /// D19: the paths of a `resources:` array whose entries are all `.copy("…")` or
    /// `.process("…")` (optionally `Resource.`-qualified; `.process` may add labelled
    /// arguments such as `localization:`); `nil` for any other form.
    static func resourcePaths(_ expression: ExprSyntax) -> [String]? {
        guard let array = expression.as(ArrayExprSyntax.self) else { return nil }
        var paths: [String] = []
        for element in array.elements {
            guard let call = element.expression.as(FunctionCallExprSyntax.self),
                  call.trailingClosure == nil,
                  let member = call.calledExpression.as(MemberAccessExprSyntax.self),
                  member.base == nil || isReference(member.base, to: "Resource"),
                  let first = call.arguments.first,
                  first.label == nil,
                  let path = stringLiteral(first.expression) else {
                return nil
            }
            let extra = call.arguments.dropFirst()
            let extraLabelled = extra.allSatisfy { $0.label != nil }
            switch member.declName.baseName.text {
            case "copy" where extra.isEmpty:
                paths.append(path)

            case "process" where extraLabelled:
                paths.append(path)

            default:
                return nil
            }
        }
        return paths
    }

    /// Whether `expression` is a plain reference to `name`.
    private static func isReference(_ expression: ExprSyntax?, to name: String) -> Bool {
        expression?.as(DeclReferenceExprSyntax.self)?.baseName.text == name
    }

    /// The elements of an array literal of plain string literals.
    static func stringLiterals(_ expression: ExprSyntax) -> [String]? {
        guard let array = expression.as(ArrayExprSyntax.self) else { return nil }
        var literals: [String] = []
        for element in array.elements {
            guard let literal = stringLiteral(element.expression) else { return nil }
            literals.append(literal)
        }
        return literals
    }

    /// The text of a string literal with no interpolation and no escape sequence.
    static func stringLiteral(_ expression: ExprSyntax) -> String? {
        guard let literal = expression.as(StringLiteralExprSyntax.self) else { return nil }
        var text = ""
        for segment in literal.segments {
            guard case let .stringSegment(part) = segment, !part.content.text.contains("\\") else {
                return nil
            }
            text += part.content.text
        }
        return text
    }
}
