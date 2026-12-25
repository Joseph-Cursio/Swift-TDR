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
///
/// A test of a large target reaches most of it, so everything that doesn't depend on the test is worked out once
/// (``ContextLines``, the names each declaration refers to), and tests that reach the same lines share one result.
struct TestContextBuilder {
    /// What a test's context is made of: its lines' ranks, ascending, and the bytes of the lines that have none.
    private struct Reached: Hashable {
        var ranks: [Int]
        var own: [[UInt8]]
    }

    private let declarations: [ContextDeclaration]
    private let index: ModuleTypeIndex
    private let lexical: LexicalReach
    private let lines: ContextLines
    /// Dotted type path → indices of its lifecycle, stored-property and attribute declarations.
    private let contextByType: [String: [Int]]
    /// A name that reaches a declaration → its number.
    private let names: [String: Int]
    /// A name's number → indices of the declarations it reaches: those that declare it, and the lifecycle,
    /// stored-property and attribute declarations of the types it names.
    private let declarationsByName: [[Int]]
    /// Declaration → the numbers of the names it refers to.
    private let namesByDeclaration: [[Int]]
    /// Declaration → the ranks of the lines it contributes, the resources it names among them.
    private let ranksByDeclaration: [[Int]]
    private var contexts: [Reached: (members: [String], hash: String)] = [:]

    /// `suites`: see ``LexicalReach``.
    init(declarations: [ContextDeclaration], index: ModuleTypeIndex, suites: Set<String>) {
        self.declarations = declarations
        self.index = index
        lexical = LexicalReach(declarations: declarations, index: index, suites: suites)
        var byName: [String: Set<Int>] = [:]
        var byType: [String: [Int]] = [:]
        var typesByName: [String: Set<String>] = [:]
        for (offset, declaration) in declarations.enumerated() {
            for name in declaration.names {
                byName[name, default: []].insert(offset)
            }
            let path = ModuleTypeIndex.key(declaration.suitePath)
            if let last = declaration.suitePath.last {
                typesByName[last, default: []].insert(path)
            }
            if declaration.role != .other {
                byType[path, default: []].append(offset)
            }
        }
        for (name, types) in typesByName {
            byName[name, default: []].formUnion(types.flatMap { byType[$0] ?? [] })
        }
        contextByType = byType
        let sortedNames = byName.keys.sorted()
        let numbers = Dictionary(uniqueKeysWithValues: sortedNames.enumerated().map { ($1, $0) })
        names = numbers
        declarationsByName = sortedNames.map { (byName[$0] ?? []).sorted() }
        namesByDeclaration = declarations.map { $0.references.names.compactMap { numbers[$0] } }
        let spelled = declarations.map { declaration in
            declaration.members.map { $0 + "\t" + declaration.text }
                + declaration.references.resources.map(ContextMember.resource)
        }
        let table = ContextLines(spelled.joined())
        lines = table
        ranksByDeclaration = spelled.map { $0.compactMap(table.rank) }
    }

    /// `entry` with ``InventoryEntry/contextMembers``, ``InventoryEntry/contextHash`` and
    /// ``InventoryEntry/reachedSupport`` set.
    mutating func applying(to entry: InventoryEntry, references: ContextReferences) -> InventoryEntry {
        var isReached = reach(from: suiteContext(of: entry.key.suitePath), references: references)
        let testLines = entry.traits.map { ContextMember.trait($0) + "\t" + $0 }
            + references.resources.map(ContextMember.resource)
        let own = Set(RankedSpellings(testLines).strings.compactMap { lines.adding($0, to: &isReached) }).sorted()
        let reached = Reached(ranks: isReached.indices.filter { isReached[$0] }, own: own.map { Array($0.utf8) })
        let context = contexts[reached] ?? lines.context(reached: reached.ranks, own: own)
        contexts[reached] = context
        var updated = entry
        updated.contextMembers = context.members
        updated.contextHash = context.hash
        updated.reachedSupport = lexical.reached(by: entry, references: references)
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

    /// For each rank of ``lines``, whether a declaration reached from `seeds` and the names in `references`,
    /// transitively by name, contributes the line.
    private func reach(from seeds: [Int], references: ContextReferences) -> [Bool] {
        var isReached = [Bool](repeating: false, count: lines.count)
        var isVisited = [Bool](repeating: false, count: declarations.count)
        var isUsed = [Bool](repeating: false, count: declarationsByName.count)
        var pending = references.names.compactMap { names[$0] }
        func visit(_ offset: Int) {
            guard !isVisited[offset] else { return }
            isVisited[offset] = true
            for rank in ranksByDeclaration[offset] {
                isReached[rank] = true
            }
            for name in namesByDeclaration[offset] where !isUsed[name] {
                pending.append(name)
            }
        }
        seeds.forEach(visit)
        while let name = pending.popLast() {
            guard !isUsed[name] else { continue }
            isUsed[name] = true
            declarationsByName[name].forEach(visit)
        }
        return isReached
    }
}
