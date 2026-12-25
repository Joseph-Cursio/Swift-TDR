import RevidCore

/// SW-14, ID-1: each test's context members and context hash, from its target's support
/// declarations (E78).
///
/// The members of a test whose suite is `S`:
/// - the lifecycle methods (`setUp`/`tearDown`, sync or async, instance or class-level,
///   `invokeTest`), `init`/`deinit`
///   and stored instance properties of `S` and, for an XCTest class, of its ancestors in the
///   target, in any file (extensions included);
/// - the attribute lists of `S` and every enclosing suite;
/// - the test's own traits;
/// - every declaration its syntactic call graph reaches: a name the test (or a reached
///   declaration) refers to reaches each support declaration that declares it, and a name
///   that names a type of the target reaches that type's lifecycle members, stored properties
///   and attributes. Followed transitively, by name, with no index, so it over-reaches rather
///   than misses (as WL-1's ``SwiftHelperIndex`` does);
/// - the resources it or a reached declaration names by literal.
///
/// The hash is SHA-256 over the sorted `member<TAB>text` lines, the text being the
/// trivia-stripped declaration (``SupportItem/text``), so formatting is not a change.
struct TestContextBuilder {
    private let declarations: [ContextDeclaration]
    private let index: ModuleTypeIndex
    private let lexical: LexicalReach
    /// Name → indices of the declarations that declare it.
    private var byName: [String: [Int]] = [:]
    /// Dotted type path → indices of its lifecycle, stored-property and attribute declarations.
    private var contextByType: [String: [Int]] = [:]
    /// A type's own name → its dotted paths.
    private var typesByName: [String: Set<String>] = [:]

    /// `suites`: see ``LexicalReach``.
    init(declarations: [ContextDeclaration], index: ModuleTypeIndex, suites: Set<String>) {
        self.declarations = declarations
        self.index = index
        lexical = LexicalReach(declarations: declarations, index: index, suites: suites)
        for (offset, declaration) in declarations.enumerated() {
            for name in declaration.names {
                byName[name, default: []].append(offset)
            }
            let path = ModuleTypeIndex.key(declaration.suitePath)
            if let last = declaration.suitePath.last {
                typesByName[last, default: []].insert(path)
            }
            if declaration.role != .other {
                contextByType[path, default: []].append(offset)
            }
        }
    }

    /// `entry` with ``InventoryEntry/contextMembers``, ``InventoryEntry/contextHash`` and
    /// ``InventoryEntry/reachedSupport`` set.
    func applying(to entry: InventoryEntry, references: ContextReferences) -> InventoryEntry {
        let (reached, resources) = reach(from: suiteContext(of: entry.key.suitePath), references: references)
        var lines: Set<String> = []
        for offset in reached {
            let declaration = declarations[offset]
            for member in declaration.members {
                lines.insert(member + "\t" + declaration.text)
            }
        }
        for trait in entry.traits {
            lines.insert(ContextMember.trait(trait) + "\t" + trait)
        }
        for resource in resources {
            lines.insert(ContextMember.resource(resource))
        }
        var updated = entry
        updated.contextMembers = Set(lines.map { String($0.prefix { $0 != "\t" }) }).sorted()
        updated.reachedSupport = lexical.reached(by: entry, references: references)
        updated.contextHash = ContentHash.sha256(lines.sorted().joined(separator: "\n"))
        return updated
    }

    /// The suite's own lifecycle members and stored properties (with an XCTest class's
    /// ancestors'), and the attribute lists of the suite and every enclosing suite.
    private func suiteContext(of suitePath: [String]) -> [Int] {
        let typePath = ModuleTypeIndex.key(suitePath)
        var offsets: [Int] = []
        for owner in [typePath] + index.ancestors(of: typePath) {
            offsets += (contextByType[owner] ?? []).filter { declarations[$0].role != .attributes }
        }
        for depth in suitePath.indices {
            let enclosing = ModuleTypeIndex.key(Array(suitePath.prefix(depth + 1)))
            offsets += (contextByType[enclosing] ?? []).filter { declarations[$0].role == .attributes }
        }
        return offsets
    }

    /// The declarations reached from `seeds` and the names in `references`, transitively by
    /// name, with every resource literal on the way.
    private func reach(
        from seeds: [Int], references: ContextReferences
    ) -> (declarations: Set<Int>, resources: Set<String>) {
        var reached: Set<Int> = []
        var pending = references.names.sorted()
        var resources = references.resources
        func visit(_ offset: Int) {
            guard reached.insert(offset).inserted else { return }
            pending += declarations[offset].references.names.sorted()
            resources.formUnion(declarations[offset].references.resources)
        }
        seeds.forEach(visit)
        var visitedNames: Set<String> = []
        while let name = pending.popLast() {
            guard visitedNames.insert(name).inserted else { continue }
            (byName[name] ?? []).forEach(visit)
            for type in (typesByName[name] ?? []).sorted() {
                (contextByType[type] ?? []).forEach(visit)
            }
        }
        return (reached, resources)
    }
}
