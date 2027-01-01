import TDReviewCore

/// D9 (#42): the support declarations of one target by where they sit, and which of them a name used somewhere finds
/// (``LexicalReach``). Declarations are indices into the list it is made from.
struct LexicalLookup {
    /// Where a name is used.
    struct Site: Hashable {
        var suitePath: [String]
        var file: String
    }

    /// How a declaration uses a name.
    enum Reference: Hashable {
        case bare(String)
        /// In a type's inheritance clause.
        case inherited(String)
        /// A member of anything else, looked up in ``ownExtensions``.
        case member(String)
        /// A member beside the name of a suite whose extension declares it, looked up in ``ownSuiteExtensions``.
        case suiteMember(String, suite: String)

        var unscoped: Self {
            if case let .inherited(name) = self { .bare(name) } else { self }
        }
    }

    /// What a reference reaches.
    struct Group: Hashable {
        /// The declarations of the name itself.
        var named: [Int] = []
        /// What the type of that name declares.
        var contents: [Int] = []
        /// The target declares that type, and doesn't only extend it.
        var isTypeDeclared = false

        var isUndeclared: Bool { named.isEmpty && !isTypeDeclared }
    }

    private let declarations: [ContextDeclaration]
    private let index: ModuleTypeIndex
    private let suites: Set<String>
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
    /// A member's name, alone and after its type's (``ContextReferences/typedMemberNames``) → what extensions of types
    /// the target doesn't declare give it, unless `private`.
    private var openMembers: [String: [Int]] = [:]

    /// `suites`: see ``LexicalReach``.
    init(declarations: [ContextDeclaration], index: ModuleTypeIndex, suites: Set<String>) {
        self.declarations = declarations
        self.index = index
        self.suites = suites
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
            if let type = declaration.suitePath.last, !index.isDeclared(path) {
                for name in declaration.names {
                    openMembers[name, default: []].append(offset)
                    openMembers[type + "." + name, default: []].append(offset)
                }
            }
            var around = declaration.suitePath
            while !around.isEmpty {
                contents[ModuleTypeIndex.key(around), default: []].append(offset)
                if suites.contains(ModuleTypeIndex.key(around)) { break }
                around.removeLast()
            }
        }
    }

    /// The declarations that the members' names in `references` may find, whatever a value whose type isn't written.
    func open(by references: ContextReferences) -> [Int] {
        openMembers.isEmpty ? [] : references.typedMemberNames.flatMap { openMembers[$0] ?? [] }
    }

    func named(by references: ContextReferences) -> [Reference] {
        var found = references.bareNames.map { name in
            references.inheritedNames.contains(name) ? Reference.inherited(name) : .bare(name)
        }
        for name in references.memberNames {
            found.append(.member(name))
            for suite in suitesByMember[name] ?? [] where references.names.contains(suite) {
                found.append(.suiteMember(name, suite: suite))
            }
        }
        return found
    }

    /// The declarations that `reference`, written at `site`, reaches.
    func resolve(_ reference: Reference, at site: Site) -> Group {
        switch reference {
        case .bare(let name):
            return resolve(name, at: site)

        case .inherited(let name):
            // A suite's names find the helpers it inherits from XCTestCase, and nothing else calls the rest of them. A
            // library may call what an extension gives any other type.
            var group = resolve(name, at: site)
            if name == "XCTestCase", suites.contains(ModuleTypeIndex.key(site.suitePath)), !group.isTypeDeclared {
                group.contents = []
            }
            return group

        case .member(let name):
            return Group(named: ownExtensions[site.file]?[name] ?? [])

        case let .suiteMember(name, suite):
            let members = ownSuiteExtensions[site.file]?[name] ?? []
            return Group(named: members.filter { declarations[$0].suitePath.last ?? "" == suite })
        }
    }

    /// The suite's lifecycle members, with an XCTest class's ancestors', and the attributes of the suites around the
    /// test.
    func suiteContext(of suitePath: [String]) -> [Int] {
        let typePath = ModuleTypeIndex.key(suitePath)
        let lifecycle = ([typePath] + index.ancestors(of: typePath)).flatMap { contextByType[$0] ?? [] }
            .filter { declarations[$0].role == .lifecycle }
        let attributes = suitePath.indices
            .flatMap { contextByType[ModuleTypeIndex.key(Array(suitePath.prefix($0 + 1)))] ?? [] }
            .filter { declarations[$0].role == .attributes }
        return lifecycle + attributes
    }

    /// The declarations `name`, used alone at `site`, finds in the innermost scope that has any. In a type, the
    /// `private` members its file gives a type or protocol the suite may inherit them from in a way the target doesn't
    /// tell (`private extension Checking`) count at file scope: Swift finds an inherited member before a global, but
    /// whether the suite inherits it isn't known.
    private func resolve(_ name: String, at site: Site) -> Group {
        for depth in (1..<site.suitePath.count + 1).reversed() {
            let types = index.lookupTypes(of: ModuleTypeIndex.key(Array(site.suitePath.prefix(depth))))
            if let found = members(named: name, of: types, from: site.file) { return found }
        }
        var found = members(named: name, of: [""], from: site.file) ?? Group()
        found.named += site.suitePath.isEmpty ? [] : ownExtensions[site.file]?[name] ?? []
        return found
    }

    /// What `types`, the nearest first, declare of `name`, as overloads of one another but for what a nearer one
    /// replaces; `nil` for nothing.
    func members(named name: String, of types: [String], from file: String) -> Group? {
        var found: [Int] = []
        var ofType: [Int]?
        var isTypeDeclared = false
        for type in types {
            let path = type.isEmpty ? name : type + "." + name
            found += (byScope[type]?[name] ?? []).filter { isVisible($0, in: file) && !isReplaced($0, by: found) }
            if ofType == nil, let members = declared(in: path, from: file) {
                ofType = members
                isTypeDeclared = index.isDeclared(path)
            }
        }
        guard !found.isEmpty || ofType != nil else { return nil }
        return Group(named: found, contents: ofType ?? [], isTypeDeclared: isTypeDeclared)
    }

    /// Whether `call`, whose name finds `group`, may be of what the group holds.
    func mayBe(_ call: BareCall, of group: Group) -> Bool {
        group.isTypeDeclared || !group.contents.isEmpty
            || group.named.contains { declarations[$0].signature?.mayAccept(call) ?? true }
    }

    private func isReplaced(_ offset: Int, by nearer: [Int]) -> Bool {
        nearer.contains { other in
            switch (declarations[other].signature, declarations[offset].signature) {
            case let (own?, inherited?): own.replaces(inherited)
            case (nil, nil): true
            default: false
            }
        }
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
