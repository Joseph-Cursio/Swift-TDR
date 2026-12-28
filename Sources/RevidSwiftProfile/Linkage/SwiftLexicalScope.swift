import SwiftSyntax

/// E123: the types some code is written in, one level per declaration around it, outermost first. An extension is one
/// level whatever it extends: `extension Outer.Suite` is not written in `Outer`, so Swift doesn't look there.
struct SwiftLexicalScope: Hashable, Sendable {
    private static let widerAccess: Set<String> = ["internal", "package", "public", "open"]

    private(set) var levels: [[String]] = []
    /// A `private extension` is around it.
    private(set) var isInPrivateExtension = false

    /// The dotted path of the innermost type; empty at file scope.
    var path: String { ModuleTypeIndex.key(levels.flatMap(\.self)) }

    /// The dotted paths of the types around it, innermost first.
    var types: [String] {
        levels.indices.reversed().map { ModuleTypeIndex.key(levels[...$0].flatMap(\.self)) }
    }

    /// Whether only its own file sees a declaration here with `modifiers`, by them or by the extension around it:
    /// `private extension` is the access of the members that don't state one. A type around it may be private too.
    func isFilePrivate(_ modifiers: DeclModifierListSyntax) -> Bool {
        let isWider = levels.count == 1
            && modifiers.contains { Self.widerAccess.contains($0.name.text) && $0.detail == nil }
        return TestSyntax.isFilePrivate(modifiers) || isInPrivateExtension && !isWider
    }

    func entering(_ names: [String], isPrivateExtension: Bool) -> Self {
        var inner = self
        inner.levels.append(names)
        inner.isInPrivateExtension = isInPrivateExtension || isPrivateExtension
        return inner
    }
}
