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

    private struct Use: Hashable {
        var name: String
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

    /// `suites` are the target's types that hold tests at either revision, so that a type that gains its first test,
    /// or loses its last, reads the same at both.
    init(declarations: [ContextDeclaration], index: ModuleTypeIndex, suites: Set<String>) {
        self.declarations = declarations
        self.index = index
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
    }

    /// What the test at `entry` reaches, sorted (NFR-1).
    func reached(by entry: InventoryEntry, references: ContextReferences) -> [ReachedSupport] {
        var reached: Set<Int> = []
        var seen: Set<Use> = []
        var pending: [Use] = []
        let test = Site(suitePath: entry.key.suitePath, file: entry.file)
        let inherited = Set(index.ancestors(of: ModuleTypeIndex.key(test.suitePath)))
        func use(_ references: ContextReferences, at site: Site) {
            pending += references.bareNames.map { Use(name: $0, site: site) }
            for name in references.memberNames {
                (ownExtensions[site.file]?[name] ?? []).forEach(visit)
                (ownSuiteExtensions[site.file]?[name] ?? [])
                    .filter { references.names.contains(declarations[$0].suitePath.last ?? "") }
                    .forEach(visit)
            }
        }
        func visit(_ offset: Int) {
            guard reached.insert(offset).inserted else { return }
            let declaration = declarations[offset]
            use(declaration.references, at: Site(suitePath: declaration.suitePath, file: declaration.file))
            // What a superclass calls may be overridden in the test's own class.
            if inherited.contains(ModuleTypeIndex.key(declaration.suitePath)) {
                use(declaration.references, at: test)
            }
        }
        suiteContext(of: entry.key.suitePath).forEach(visit)
        use(references, at: test)
        while let next = pending.popLast() {
            guard seen.insert(next).inserted else { continue }
            resolve(next).forEach(visit)
        }
        return Set(reached.map { ReachedSupport(file: declarations[$0].file, text: declarations[$0].text) })
            .sorted { ($0.file, $0.text) < ($1.file, $1.text) }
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

    /// The declarations `use` finds in the innermost scope that has any. In a type, the `private` members its file
    /// gives a type or protocol the suite may inherit them from (`private extension XCTestCase`) count at file scope:
    /// Swift finds an inherited member before a global, but whether the suite inherits it isn't known.
    private func resolve(_ use: Use) -> [Int] {
        let inherited = use.site.suitePath.isEmpty ? [] : ownExtensions[use.site.file]?[use.name] ?? []
        for depth in (0...use.site.suitePath.count).reversed() {
            let scope = ModuleTypeIndex.key(Array(use.site.suitePath.prefix(depth)))
            for owner in [scope] + (depth == 0 ? [] : index.ancestors(of: scope)) {
                let named = (byScope[owner]?[use.name] ?? []).filter { isVisible($0, in: use.site.file) }
                let type = declared(in: owner.isEmpty ? use.name : owner + "." + use.name, from: use.site.file)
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
