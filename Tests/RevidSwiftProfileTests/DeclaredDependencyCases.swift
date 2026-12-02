import Foundation
import Testing

/// E91: dependency statements that reach code the manifest declares, on swift-async-algorithms'
/// manifest shape (``AsyncAlgorithmsManifestFixture``), for ``ManifestStaticNotionTests``. Each
/// declared function changes every target's settings through E85's loop, which leaves the targets read.
enum DeclaredDependencyCases {
    /// A declaration the manifest adds and the dependency statement at base and at head.
    struct Case: Sendable, CustomTestStringConvertible {
        var name: String
        var declarations: String
        var base: String
        var head: String
        var testDescription: String { name }
    }

    /// The fixture with `declarations` added and its first dependency statement replaced by `statement`.
    static func declaring(_ declarations: String, statement: String) -> String {
        AsyncAlgorithmsManifestFixture.manifest.replacingOccurrences(
            of: "  package.dependencies += [\n    .package(path: \"../swift-collections\")\n  ]",
            with: "  " + statement
        ) + "\n" + declarations + "\n"
    }

    /// Settings every test target inherits, set from code the manifest declares.
    static let loop = "for target in package.targets { target.swiftSettings = [.define(\"LOCAL\")] }"
    static let pathC = "[.package(path: \"../c\")]"

    static let staticMember = Case(
        name: "a static member called through its type",
        declarations: "enum Deps {\n  static func remote() -> [Package.Dependency] { [] }\n"
            + "  static func local() -> [Package.Dependency] { " + loop + "; return [] }\n}",
        base: "package.dependencies += Deps.remote()", head: "package.dependencies += Deps.local()"
    )

    static let upperCaseFunction = Case(
        name: "a free function named in upper case",
        declarations: "func Remote() -> [Package.Dependency] { [] }\n"
            + "func Local() -> [Package.Dependency] { " + loop + "; return [] }",
        base: "package.dependencies += Remote()", head: "package.dependencies += Local()"
    )

    static let implicitMember = Case(
        name: "an implicit member added to Package.Dependency",
        declarations: "extension Package.Dependency {\n  static func local() -> Package.Dependency { "
            + loop + "; return .package(path: \"../c\") }\n}",
        base: "package.dependencies += " + pathC, head: "package.dependencies += [.local()]"
    )

    static let computed = Case(
        name: "a computed variable, read with no call",
        declarations: "var localDependencies: [Package.Dependency] { " + loop + "; return [] }",
        base: "package.dependencies += []", head: "package.dependencies += localDependencies"
    )

    static let operatorFunction = Case(
        name: "the statement's own += declared by the manifest",
        declarations: "func += (lhs: inout [Package.Dependency], rhs: [Package.Dependency]) {\n  "
            + loop + "; lhs.append(contentsOf: rhs)\n}",
        base: "package.dependencies += " + pathC, head: "package.dependencies += [.package(path: \"../d\")]"
    )

    static let appendOverload = Case(
        name: "an append overload declared by the manifest",
        declarations: "extension Array where Element == Package.Dependency {\n"
            + "  mutating func append(_ element: Element) { " + loop + " }\n}",
        base: "package.dependencies.append(.package(path: \"../c\"))",
        head: "package.dependencies.append(.package(path: \"../d\"))"
    )

    static let all = [staticMember, upperCaseFunction, implicitMember, computed, operatorFunction, appendOverload]
}
