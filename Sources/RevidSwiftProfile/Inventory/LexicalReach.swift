import RevidCore

/// D9 (#42): the support declarations a test reaches, each name looked up as Swift does: in the type it is used in
/// (with a class's ancestors in the target), then in each type around it, then at file scope, stopping at the first
/// that declares it. A `private` declaration is seen in its own file only.
///
/// ``TestContextBuilder`` goes by name alone, so that it never misses what a test may reach; two suites' helpers of
/// one name are both members of every test that uses the name, and which one a test calls can't be read from it.
///
/// A test reaches its suite's lifecycle members, the attributes of its suites, and what its names and those of every
/// declaration reached resolve to. A type's name reaches what the type declares, without the test suites nested in it.
/// A member of anything else (`ledger.total`, `Ledger.total`) isn't looked up, since a value's type isn't known. Only
/// what the file's own extensions declare `private` under that name is reached: another file's may be different.
struct LexicalReach {
    /// Where a name is used.
    private struct Site: Hashable {
        var suitePath: [String]
        var file: String
    }

    /// How a declaration uses a name.
    private enum Reference: Hashable {
        case bare(String)
        /// A member of anything else, looked up in ``ownExtensions``.
        case member(String)
        /// A member beside the name of a suite whose extension declares it, looked up in ``ownSuiteExtensions``.
        case suiteMember(String, suite: String)
    }

    private struct Use: Hashable {
        var reference: Int
        var site: Site
    }

    private let declarations: [ContextDeclaration]
    private let index: ModuleTypeIndex
    /// Dotted type path (empty at file scope) → name → indices of the declarations there.
    private var byScope: [String: [String: [Int]]] = [:]
    /// Dotted type path → indices of what is declared in it and in its nested types, without test suites and what
    /// extensions declare `private`.
    private var contents: [String: [Int]] = [:]
    /// Dotted type path → indices of its lifecycle members and attributes.
    private var contextByType: [String: [Int]] = [:]
    /// File → name → indices of the `private` declarations in its extensions of types that aren't test suites.
    private var ownExtensions: [String: [String: [Int]]] = [:]
    /// The same for its extensions of test suites, reached only beside the suite's name (`Ledger.fits`).
    private var ownSuiteExtensions: [String: [String: [Int]]] = [:]
    /// A member's name → the names of the suites in ``ownSuiteExtensions`` that declare it.
    private var suitesByMember: [String: Set<String>] = [:]
    /// The distinct references of all declarations.
    private var references: [Reference] = []
    /// Declaration → its references, as indices in ``references``.
    private var referencesByDeclaration: [[Int]] = []
    /// The distinct groups of declarations that a reference reaches from where a declaration makes it. Many reach one
    /// group, so a test follows each once.
    private var groups: [[Int]] = []
    /// Declaration → the groups it reaches, as indices in ``groups``, whichever test reaches it.
    private var groupsByDeclaration: [[Int]] = []
    /// What a test can reach, distinct and sorted (NFR-1).
    private let items: [ReachedSupport]
    /// Declaration → its index in ``items``.
    private let itemByDeclaration: [Int]

    /// `suites` are the target's types that hold tests at either revision, so that a type that gains its first test,
    /// or loses its last, reads the same at both.
    init(declarations: [ContextDeclaration], index: ModuleTypeIndex, suites: Set<String>) {
        self.declarations = declarations
        self.index = index
        let support = declarations.map { ReachedSupport(file: $0.file, text: $0.text) }
        let sorted = Set(support).sorted { ($0.file, $0.text) < ($1.file, $1.text) }
        let itemIndex = Dictionary(uniqueKeysWithValues: sorted.enumerated().map { ($1, $0) })
        items = sorted
        itemByDeclaration = support.map { itemIndex[$0, default: 0] }
        for (offset, declaration) in declarations.enumerated() {
            let path = ModuleTypeIndex.key(declaration.suitePath)
            for name in declaration.names {
                byScope[path, default: [:]][name, default: []].append(offset)
            }
            if declaration.role == .lifecycle || declaration.role == .attributes {
                contextByType[path, default: []].append(offset)
            }
            if declaration.visibility == .fileInExtension {
                for name in declaration.names {
                    if suites.contains(path) {
                        ownSuiteExtensions[declaration.file, default: [:]][name, default: []].append(offset)
                        suitesByMember[name, default: []].insert(declaration.suitePath.last ?? "")
                    } else {
                        ownExtensions[declaration.file, default: [:]][name, default: []].append(offset)
                    }
                }
                continue
            }
            var around = declaration.suitePath
            while !around.isEmpty {
                contents[ModuleTypeIndex.key(around), default: []].append(offset)
                if suites.contains(ModuleTypeIndex.key(around)) { break }
                around.removeLast()
            }
        }
        numberReferences()
        numberGroups()
    }

    private mutating func numberReferences() {
        var numbers: [Reference: Int] = [:]
        for declaration in declarations {
            referencesByDeclaration.append(named(by: declaration.references).map { reference in
                if let number = numbers[reference] { return number }
                numbers[reference] = references.count
                references.append(reference)
                return references.count - 1
            })
        }
    }

    private mutating func numberGroups() {
        var numbers: [[Int]: Int] = [:]
        var numbersByUse: [Use: Int] = [:]
        for (offset, declaration) in declarations.enumerated() {
            let site = Site(suitePath: declaration.suitePath, file: declaration.file)
            groupsByDeclaration.append(referencesByDeclaration[offset].map { reference in
                let use = Use(reference: reference, site: site)
                if let number = numbersByUse[use] { return number }
                let group = resolve(references[reference], at: site)
                let number = numbers[group] ?? groups.count
                if number == groups.count { groups.append(group) }
                numbers[group] = number
                numbersByUse[use] = number
                return number
            })
        }
    }

    /// What the test at `entry` reaches, sorted (NFR-1).
    func reached(by entry: InventoryEntry, references: ContextReferences) -> [ReachedSupport] {
        let test = Site(suitePath: entry.key.suitePath, file: entry.file)
        let inherited = Set(index.ancestors(of: ModuleTypeIndex.key(test.suitePath)))
        var isVisited = [Bool](repeating: false, count: declarations.count)
        var isReached = [Bool](repeating: false, count: items.count)
        var isFollowed = [Bool](repeating: false, count: groups.count)
        var isInherited = [Bool](repeating: false, count: self.references.count)
        var pending = suiteContext(of: entry.key.suitePath)
        pending += named(by: references).flatMap { resolve($0, at: test) }
        while let offset = pending.popLast() {
            guard !isVisited[offset] else { continue }
            isVisited[offset] = true
            isReached[itemByDeclaration[offset]] = true
            for group in groupsByDeclaration[offset] where !isFollowed[group] {
                isFollowed[group] = true
                pending += groups[group]
            }
            // What a superclass calls may be overridden in the test's own class.
            guard !inherited.isEmpty, inherited.contains(ModuleTypeIndex.key(declarations[offset].suitePath)) else {
                continue
            }
            for reference in referencesByDeclaration[offset] where !isInherited[reference] {
                isInherited[reference] = true
                pending += resolve(self.references[reference], at: test)
            }
        }
        return items.indices.filter { isReached[$0] }.map { items[$0] }
    }

    private func named(by references: ContextReferences) -> [Reference] {
        var named = references.bareNames.map(Reference.bare)
        for name in references.memberNames {
            named.append(.member(name))
            for suite in suitesByMember[name] ?? [] where references.names.contains(suite) {
                named.append(.suiteMember(name, suite: suite))
            }
        }
        return named
    }

    /// The declarations that `reference`, written at `site`, reaches.
    private func resolve(_ reference: Reference, at site: Site) -> [Int] {
        switch reference {
        case .bare(let name):
            resolve(name, at: site)

        case .member(let name):
            ownExtensions[site.file]?[name] ?? []

        case let .suiteMember(name, suite):
            (ownSuiteExtensions[site.file]?[name] ?? []).filter { declarations[$0].suitePath.last ?? "" == suite }
        }
    }

    /// The suite's lifecycle members, with an XCTest class's ancestors', and the attributes of the suites around the
    /// test.
    private func suiteContext(of suitePath: [String]) -> [Int] {
        let typePath = ModuleTypeIndex.key(suitePath)
        let lifecycle = ([typePath] + index.ancestors(of: typePath)).flatMap { contextByType[$0] ?? [] }
            .filter { declarations[$0].role == .lifecycle }
        let attributes = suitePath.indices
            .flatMap { contextByType[ModuleTypeIndex.key(Array(suitePath.prefix($0 + 1)))] ?? [] }
            .filter { declarations[$0].role == .attributes }
        return lifecycle + attributes
    }

    /// The declarations `name`, used alone at `site`, finds in the innermost scope that has any. In a type, the
    /// `private` members its file gives a type or protocol the suite may inherit them from (`private extension
    /// XCTestCase`) count at file scope: Swift finds an inherited member before a global, but whether the suite
    /// inherits it isn't known.
    private func resolve(_ name: String, at site: Site) -> [Int] {
        let inherited = site.suitePath.isEmpty ? [] : ownExtensions[site.file]?[name] ?? []
        for depth in (0...site.suitePath.count).reversed() {
            let scope = ModuleTypeIndex.key(Array(site.suitePath.prefix(depth)))
            for owner in [scope] + (depth == 0 ? [] : index.ancestors(of: scope)) {
                let named = (byScope[owner]?[name] ?? []).filter { isVisible($0, in: site.file) }
                let type = declared(in: owner.isEmpty ? name : owner + "." + name, from: site.file)
                if !named.isEmpty || type != nil { return named + (type ?? []) + (depth == 0 ? inherited : []) }
            }
        }
        return inherited
    }

    /// What the type at `path` declares; `nil` when it sees no such type in the target. A private
    /// type is its own file's, and the only one of its name there.
    private func declared(in path: String, from file: String) -> [Int]? {
        let types = index.declarations[path] ?? []
        let isOwn = types.contains { $0.isFilePrivate && $0.placement.file == file }
        let others = Set(types.filter { $0.isFilePrivate && $0.placement.file != file }.map(\.placement.file))
        let members = (contents[path] ?? []).filter { offset in
            let place = declarations[offset].file
            return isOwn ? place == file : !others.contains(place)
        }
        let isSeen = isOwn || !members.isEmpty || types.contains { !$0.isFilePrivate }
        return isSeen ? members : nil
    }

    private func isVisible(_ offset: Int, in file: String) -> Bool {
        declarations[offset].visibility == .target || declarations[offset].file == file
    }
}
