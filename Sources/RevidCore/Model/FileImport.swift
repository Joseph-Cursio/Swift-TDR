/// One import of a test file, as classification compares it (E138, E146).
public struct FileImport: Hashable, Sendable {
    /// The whole declaration as written, attributes included, after the `#if` conditions around it.
    public var text: String
    /// The `#if` conditions around it; empty for none, and for one that only asks whether the module is there.
    public var conditions: String
    public var module: String
    /// The declaration or submodule after the module's name, as `total` in `import func Kit.total`; empty for none.
    public var member: String
    /// It imports one declaration, which then wins over those of the same name in other modules.
    public var isScoped: Bool
    /// `@_exported`: every file of the target sees the module.
    public var isExported = false
    /// It is the test framework: a file that changes it still takes its names from the modules it did.
    public var isTestFramework = false
    /// The test target whose file has it.
    public var target = ""

    public init(text: String, module: String, conditions: String = "", member: String = "", isScoped: Bool = false) {
        self.text = text
        self.conditions = conditions
        self.module = module
        self.member = member
        self.isScoped = isScoped
    }

    /// What is imported and when, without attributes such as `@testable`.
    var subject: [String] { [conditions, module, member, isScoped ? "scoped" : ""] }

    /// E146: whether a name in the file may come from another module than it did, though the file still compiles: one
    /// module's import went and another's came, or the import of a single declaration came or went. A whole module
    /// that is only added, or only removed, doesn't count: where two modules declare a name alike, the call is mostly
    /// an error, so the import can't redirect it unnoticed. E146 lists the exceptions.
    static func mayRedirect(from base: [Self], to head: [Self]) -> Bool {
        var removed = difference(base, without: head)
        var added = difference(head, without: base)
        // One `#if` around them all came, went or changed: that decides whether they are there, not which of them is. A
        // scoped import keeps its condition, as the file compiles without it too, and the call then goes elsewhere.
        if Set(removed.map(\.conditions)).count == 1, Set(added.map(\.conditions)).count == 1 {
            let (old, new) = (removed.map(\.unconditional), added.map(\.unconditional))
            (removed, added) = (difference(old, without: new), difference(new, without: old))
        }
        let gained = added.filter { new in !new.isTestFramework && !base.contains { $0.covers(new) } }
        let gone = removed.filter { old in !old.isTestFramework && !head.contains { $0.covers(old) } }
        if gained.contains(where: { new in gone.contains { $0.module != new.module } }) {
            return true
        }
        return removed.contains { old in old.isScoped && !added.contains { $0.isWhole(of: old) } }
            || added.contains { new in new.isScoped && !removed.contains { $0.isWhole(of: new) } }
    }

    /// A whole module without its condition.
    private var unconditional: Self {
        guard !isScoped else { return self }
        var copy = self
        copy.conditions = ""
        return copy
    }

    private static func difference(_ imports: [Self], without others: [Self]) -> [Self] {
        let subjects = Set(others.map(\.subject))
        return imports.filter { !subjects.contains($0.subject) }
    }

    /// Whether this import already gave the file all that `other` does, wherever `other` is compiled.
    private func covers(_ other: Self) -> Bool {
        !isScoped && member.isEmpty && module == other.module && (conditions.isEmpty || conditions == other.conditions)
    }

    /// Whether this is the whole module of the single declaration that `other` imports, under the same conditions.
    private func isWhole(of other: Self) -> Bool {
        !isScoped && module == other.module && conditions == other.conditions
    }
}
