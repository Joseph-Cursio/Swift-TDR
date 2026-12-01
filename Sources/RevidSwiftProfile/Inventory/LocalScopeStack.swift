/// D12: the lexical scopes ``LocalScopeResolver`` is inside, innermost last, each mapping a
/// name to the binding it declares (an index into ``LocalBindingTable``).
struct LocalScopeStack {
    private var scopes: [[String: Int]] = [[:]]
    /// Names whose own initializer (or nested function body) is being walked, with the scope
    /// count at that point: a use of one of them that resolves to a binding outside the
    /// initializer is left alone (D12).
    private var ownInitializerNames: [(name: String, depth: Int)] = []

    mutating func push() {
        scopes.append([:])
    }

    /// Leaves the innermost scope; returns what it declared.
    @discardableResult
    mutating func pop() -> [String: Int] {
        scopes.removeLast()
    }

    /// Declares `name` as `binding` in the innermost scope.
    mutating func bind(_ name: String, to binding: Int) {
        scopes[scopes.count - 1][name] = binding
    }

    /// Declares every name of `declared` in the innermost scope (a `guard`'s bindings).
    mutating func merge(_ declared: [String: Int]) {
        scopes[scopes.count - 1].merge(declared) { _, new in new }
    }

    /// Starts walking the initializer (or body) that declares `names`.
    mutating func enterOwnInitializer(of names: [String]) {
        let depth = scopes.count
        ownInitializerNames += names.map { ($0, depth) }
    }

    /// Ends walking the initializer that declares `count` names.
    mutating func leaveOwnInitializer(count: Int) {
        ownInitializerNames.removeLast(count)
    }

    /// The binding `name` resolves to here, or `nil` (not a local, or a name in its own
    /// initializer).
    func lookup(_ name: String) -> Int? {
        for depth in scopes.indices.reversed() {
            guard let binding = scopes[depth][name] else {
                continue
            }
            let insideOwnInitializer = ownInitializerNames.contains { $0.name == name && depth < $0.depth }
            return insideOwnInitializer ? nil : binding
        }
        return nil
    }
}
