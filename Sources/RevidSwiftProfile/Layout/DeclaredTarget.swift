/// One target as `Package.swift` spells it, before any layout rule is applied (D19).
struct DeclaredTarget: Hashable, Sendable {
    /// The manifest function that declared it.
    enum Declaration: String, Hashable, Sendable {
        case target, testTarget, executableTarget, macro, plugin, systemLibrary, binaryTarget
    }

    var name: String
    var declaration: Declaration
    /// `path:` as written, if given.
    var path: String?
    /// `exclude:` entries as written, relative to the target's root.
    var exclude: [String]
    /// Names of the package's own targets this one depends on (`"Name"`, `.target(name:)`,
    /// `.byName(name:)`); `.product(...)` dependencies are external and left out.
    var dependencies: [String]
    /// D19: the paths of `resources:` rules (`.copy("…")` / `.process("…")`), as written,
    /// relative to the target's root.
    var resources: [String] = []
}
