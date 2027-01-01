import TDReviewCore

/// D9 (#42): the support declarations a test reaches, each name looked up as Swift does: in the type it is used in
/// (with what it inherits, ``ModuleTypeIndex/lookupTypes(of:)``), then in each type around it, then at file scope,
/// stopping at the first that declares it. A `private` declaration is seen in its own file only.
///
/// ``TestContextBuilder`` goes by name alone, so that it never misses what a test may reach; two suites' helpers of
/// one name are both members of every test that uses the name, and which one a test calls can't be read from it.
///
/// A test reaches its suite's lifecycle members, the attributes of its suites, and what its names and those of every
/// declaration reached resolve to. A type's name reaches what the type declares, without the test suites nested in it.
/// A member of anything else (`ledger.total`, `Ledger.total`) isn't looked up, since a value's type isn't known. Only
/// what the file's own extensions declare `private` under that name is reached: another file's may be different. What
/// other extensions of a type outside the target declare under it is listed as ``ReachedSupport/Kind/member(_:)``.
///
/// For a target a test moved into or out of, a name nothing in the target declares is looked up in the test-support
/// targets that the file using it imports, and the resources the reached code names are listed too
/// (``TargetSurroundings``, #48).
struct LexicalReach {
    private typealias Site = LexicalLookup.Site
    private typealias Reference = LexicalLookup.Reference
    private typealias Group = LexicalLookup.Group

    private struct Use: Hashable {
        var reference: Int
        var site: Site
    }

    private let declarations: [ContextDeclaration]
    private let index: ModuleTypeIndex
    private let lookup: LexicalLookup
    private let surroundings: TargetSurroundings
    /// Declaration → those of its own members' names.
    private var openByDeclaration: [[Int]] = []
    /// Declaration → its dotted type path (empty at file scope) when it is a function, not a lifecycle member.
    private var functionScopes: [String?] = []
    /// Declaration → the functions it is sure to call by their names alone.
    private var calleesByDeclaration: [[Int]] = []
    private let outsideNames: Set<String>
    /// The distinct references of all declarations.
    private var references: [Reference] = []
    /// Declaration → its references, as indices in ``references``.
    private var referencesByDeclaration: [[Int]] = []
    /// The distinct groups of declarations that a reference reaches from where a declaration makes it. Many reach one
    /// group, so a test follows each once.
    private var groups: [Group] = []
    /// Declaration → the groups it reaches, as indices in ``groups``, whichever test reaches it.
    private var groupsByDeclaration: [[Int]] = []
    /// What a test can reach, distinct and sorted (NFR-1).
    private let items: [ReachedSupport]
    /// Declaration → its index in ``items``.
    private let itemByDeclaration: [Int]

    /// `suites` are the target's types that hold tests at either revision, so that a type that gains its first test,
    /// or loses its last, reads the same at both. `outsideNames` are those that another module declares a function of,
    /// as far as is known.
    init(
        declarations: [ContextDeclaration],
        index: ModuleTypeIndex,
        suites: Set<String>,
        outsideNames: Set<String> = [],
        surroundings: TargetSurroundings = TargetSurroundings()
    ) {
        self.declarations = declarations
        self.index = index
        lookup = LexicalLookup(declarations: declarations, index: index, suites: suites)
        self.surroundings = surroundings
        self.outsideNames = outsideNames
        let support = declarations.map { ReachedSupport(file: $0.file, text: $0.text) }
        let sorted = Set(support).sorted { ($0.file, $0.text) < ($1.file, $1.text) }
        let itemIndex = Dictionary(uniqueKeysWithValues: sorted.enumerated().map { ($1, $0) })
        items = sorted
        itemByDeclaration = support.map { itemIndex[$0, default: 0] }
        functionScopes = declarations.map { declaration in
            guard declaration.signature != nil, declaration.role == .other else { return nil }
            return ModuleTypeIndex.key(declaration.suitePath)
        }
        openByDeclaration = declarations.map { lookup.open(by: $0.references) }
        numberReferences()
        numberGroups()
    }

    private mutating func numberReferences() {
        var numbers: [Reference: Int] = [:]
        for declaration in declarations {
            referencesByDeclaration.append(lookup.named(by: declaration.references).map { reference in
                if let number = numbers[reference] { return number }
                numbers[reference] = references.count
                references.append(reference)
                return references.count - 1
            })
        }
    }

    private mutating func numberGroups() {
        var numbers: [Group: Int] = [:]
        var numbersByUse: [Use: Int] = [:]
        for (offset, declaration) in declarations.enumerated() {
            let site = Site(suitePath: declaration.suitePath, file: declaration.file)
            groupsByDeclaration.append(referencesByDeclaration[offset].map { reference in
                let use = Use(reference: reference, site: site)
                if let number = numbersByUse[use] { return number }
                let group = lookup.resolve(references[reference], at: site)
                let number = numbers[group] ?? groups.count
                if number == groups.count { groups.append(group) }
                numbers[group] = number
                numbersByUse[use] = number
                return number
            })
            let calls = declaration.references.calls
            calleesByDeclaration.append(zip(referencesByDeclaration[offset], groupsByDeclaration[offset]).flatMap {
                callees(of: references[$0], in: groups[$1], by: calls)
            })
        }
    }

    /// E106: the functions that the `calls` of `reference`'s name are sure to be of. A call is when it fits one and may
    /// be of no other declaration in `group`, and no other module is known to declare a function of the name.
    private func callees(of reference: Reference, in group: Group, by calls: [String: Set<BareCall>]) -> [Int] {
        guard case let .bare(name) = reference, !group.named.isEmpty, group.contents.isEmpty,
              !outsideNames.contains(name) else { return [] }
        return (calls[name] ?? []).compactMap { call in
            let fitting = group.named.filter { declarations[$0].signature?.mayAccept(call) ?? true }
            guard fitting.count == 1, functionScopes[fitting[0]] != nil,
                  declarations[fitting[0]].signature?.accepts(call) == true else { return nil }
            return fitting[0]
        }
    }

    /// What the test at `entry` reaches, sorted (NFR-1).
    func reached(by entry: InventoryEntry, references: ContextReferences) -> [ReachedSupport] {
        let site = Site(suitePath: entry.key.suitePath, file: entry.file)
        let types = index.lookupTypes(of: ModuleTypeIndex.key(site.suitePath))
        var start = Start(site: site)
        start.pending = lookup.suiteContext(of: site.suitePath)
        start.scopes = Set(site.suitePath.indices.flatMap { depth in
            index.lookupTypes(of: ModuleTypeIndex.key(Array(site.suitePath.prefix(depth + 1))))
        })
        start.inherited = Set(types.dropFirst().filter(index.isDeclared))
        start.outerTypes = types.filter { !index.isDeclared($0) }
        start.open = lookup.open(by: references)
        start.resources = references.resources
        for name in lookup.named(by: references) {
            let group = lookup.resolve(name, at: site)
            if group.isUndeclared, case let .bare(name) = name.unscoped {
                start.unresolved[name, default: OutsideUse()].add(name, in: references, file: site.file)
            }
            start.groups.append(group)
            start.callees += callees(of: name, in: group, by: references.calls)
        }
        return reached(from: start)
    }

    /// Where a walk starts: what a test names, and what it reaches whatever it names.
    private struct Start {
        var site: Site
        var groups: [Group] = []
        var callees: [Int] = []
        var pending: [Int] = []
        /// The types whose functions the test can call by their names alone.
        var scopes: Set<String> = []
        /// The names that nothing in the target declares.
        var unresolved: [String: OutsideUse] = [:]
        var open: [Int] = []
        var resources: Set<String> = []
        /// The types whose members may use what the suite declares.
        var inherited: Set<String> = []
        /// The types the suite inherits from that the target doesn't declare.
        var outerTypes: [String] = []
    }

    private func reached(from start: Start) -> [ReachedSupport] {
        var isVisited = [Bool](repeating: false, count: declarations.count)
        var isReached = [Bool](repeating: false, count: items.count)
        var isFollowed = [Bool](repeating: false, count: groups.count)
        var isInherited = [Bool](repeating: false, count: references.count)
        var openOffsets = Set(start.open)
        var (resources, unresolved, pending) = (start.resources, start.unresolved, start.pending)
        func follow(_ group: Group) {
            pending += group.named
            pending += group.contents
        }
        start.groups.forEach(follow)
        while let offset = pending.popLast() {
            guard !isVisited[offset] else { continue }
            isVisited[offset] = true
            isReached[itemByDeclaration[offset]] = true
            openOffsets.formUnion(openByDeclaration[offset])
            if surroundings.hasResources {
                resources.formUnion(declarations[offset].references.resources)
            }
            if !surroundings.support.isEmpty {
                let declaration = declarations[offset]
                for name in unresolvedNames(of: offset) {
                    unresolved[name, default: OutsideUse()]
                        .add(name, in: declaration.references, file: declaration.file)
                }
            }
            for group in groupsByDeclaration[offset] where !isFollowed[group] {
                isFollowed[group] = true
                follow(groups[group])
            }
            // What a superclass or a protocol's extension calls may be the test's own suite's.
            guard !start.inherited.isEmpty,
                  start.inherited.contains(ModuleTypeIndex.key(declarations[offset].suitePath)) else {
                continue
            }
            for reference in referencesByDeclaration[offset] where !isInherited[reference] {
                isInherited[reference] = true
                follow(lookup.resolve(references[reference], at: start.site))
            }
        }
        let helpers = helperItems(from: start, visited: isVisited)
        let found = items.indices.filter { isReached[$0] }.map { offset in
            var item = items[offset]
            if helpers.contains(offset) { item.kind = .helper }
            return item
        }
        let beyond = openOffsets.filter { !isVisited[$0] }.map(member) + surroundings.resources(named: resources)
            + imported(unresolved, outerTypes: start.outerTypes)
        return beyond.isEmpty ? found : (found + beyond).sorted { ($0.file, $0.text) < ($1.file, $1.text) }
    }

    /// E106: the functions of the test's scopes that it, or a declaration it reaches, is sure to call, as items.
    private func helperItems(from start: Start, visited: [Bool]) -> Set<Int> {
        var found: Set<Int> = []
        func add(_ callees: [Int]) {
            for offset in callees {
                if let scope = functionScopes[offset], scope.isEmpty || start.scopes.contains(scope) {
                    found.insert(itemByDeclaration[offset])
                }
            }
        }
        add(start.callees)
        for offset in calleesByDeclaration.indices where visited[offset] {
            add(calleesByDeclaration[offset])
        }
        return found
    }

    private func unresolvedNames(of offset: Int) -> [String] {
        zip(referencesByDeclaration[offset], groupsByDeclaration[offset]).compactMap { reference, group in
            guard groups[group].isUndeclared, case let .bare(name) = references[reference].unscoped else { return nil }
            return name
        }
    }

    /// SW-10: what the names in `uses` reach in the test-support targets that one of the files using them imports. A
    /// member that the suite inherits is found through any file's import.
    private func imported(_ uses: [String: OutsideUse], outerTypes: [String]) -> [ReachedSupport] {
        guard !uses.isEmpty else { return [] }
        return surroundings.support.flatMap { target -> [ReachedSupport] in
            guard index.imports.values.contains(where: { $0.whole[target.module] != nil }) else { return [] }
            return uses.sorted { $0.key < $1.key }.flatMap { name, use in
                target.reach.reached(
                    named: name, by: use, outerTypes: outerTypes,
                    imports: use.files.compactMap { index.imports[$0]?.whole[target.module] }
                )
            }
        }
    }

    /// SW-10: what a name that nothing in a test target declares reaches in this test-support target of it.
    /// `outerTypes` are those the test's suite inherits from, and `imports` tell of each import of this target in the
    /// files of the `use` whether it is `@testable`. A type that this target only extends is reached by its members'
    /// names there, not by its own.
    private func reached(
        named name: String, by use: OutsideUse, outerTypes: [String], imports: [Bool]
    ) -> [ReachedSupport] {
        let types = outerTypes.flatMap(index.lookupTypes)
        let isTestable = imports.contains(true)
        guard var group = lookup.members(named: name, of: types, from: "")
            ?? (imports.isEmpty ? nil : lookup.members(named: name, of: [""], from: "")) else { return [] }
        group.named.removeAll { offset in
            let declaration = declarations[offset]
            return !isTestable && !declaration.isExported || !use.mayBe(of: declaration.signature)
        }
        let isTypeSeen = index.protocols.contains(name) && !group.named.isEmpty
            || index.declarations[name] != nil && index.isSeen(name, isTestable: isTestable)
        if !isTypeSeen { group.contents = [] }
        // Each overload apart, so that it is compared with the one of its signature.
        let overloads = Dictionary(grouping: group.named) { declarations[$0].signature?.spelled ?? "" }
        return overloads.merging(["": []]) { own, _ in own }.sorted { $0.key < $1.key }.flatMap { spelled, named in
            var start = Start(site: Site(suitePath: [], file: ""))
            start.groups = [Group(named: named, contents: spelled.isEmpty ? group.contents : [])]
            return reached(from: start).filter { $0.kind == .helper || $0.kind == .declaration }
                .map { ReachedSupport(file: $0.file, text: $0.text, kind: .imported(name + spelled)) }
        }
    }

    /// The declaration as a member that a value of its type may have.
    private func member(_ offset: Int) -> ReachedSupport {
        let declaration = declarations[offset]
        let name = (declaration.suitePath + declaration.names).joined(separator: ".")
        let spelled = name + (declaration.signature?.spelled ?? "")
        return ReachedSupport(file: declaration.file, text: declaration.text, kind: .member(spelled))
    }
}
