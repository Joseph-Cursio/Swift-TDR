import SwiftSyntax
import TDReviewCore

/// D12: the local bindings of one test body, resolved lexically (``LocalScopeResolver``), and
/// how a canonical text refers to them.
///
/// Every use of a local in scope is written as the placeholder `⟨id⟩`, where `id` numbers the
/// body's bindings in declaration order (``LocalBindingFact/id``); a use inside `k` closures of
/// the text being written reads `⟨id@k⟩`, so an inlined form can be shifted by those closures
/// (D12). The profile records what each binding stands for (``facts()``); the comparator pairs
/// the base and head bindings and rewrites the placeholders (binding pairing, D12). A name in
/// its own initializer and a member name are never uses.
///
/// A binding's *pairing definition* is the canonical text of its initializer with literals
/// (including the member literals `.small` and `Size.small`) written as ``literalPlaceholder``
/// and other locals as their placeholders, then its mutations (``LocalBindingTable+Facts``).
/// Its *inline form* is the same with literal values kept.
///
/// A closure parameter used inside the closure that the text contains reads `$depth.index`
/// (``closureParameterText(for:root:)``), named or anonymous alike; used in a text inside its
/// closure (an assertion in a `forEach` body), it is a placeholder like any local.
struct LocalBindingTable {
    /// What a literal inside a pairing definition reads as (D12, D13: the literal itself is an
    /// input literal of the body).
    static let literalPlaceholder = "#lit"
    /// How a mutation refers to the binding it mutates (D12).
    static let selfPlaceholder = "⟨self⟩"

    private(set) var bindings: [LocalBinding] = []
    /// The identifier token of each resolved use → its binding.
    private(set) var uses: [SyntaxIdentifier: Int] = [:]
    /// Each resolved use's token, by binding.
    private var useTokens: [Int: [TokenSyntax]] = [:]
    /// The declaring identifier token of each binding → that binding.
    private(set) var declarations: [SyntaxIdentifier: Int] = [:]
    /// Each closure in the body that is passed to a call → that call's receiver, name and other
    /// arguments (D12).
    private(set) var closureCallSites: [SyntaxIdentifier: ClosureCallSite] = [:]
    /// Each closure in the body → how many parameters it names.
    private(set) var closureParameterCounts: [SyntaxIdentifier: Int] = [:]
    /// A nested function's own name inside its body → that function's declaration (D12).
    private(set) var selfReferences: [SyntaxIdentifier: SyntaxIdentifier] = [:]
    /// Each binding's id: its rank by declaring position.
    private(set) var ids: [Int] = []
    /// The test body the table resolves (D12: a `defer` directly in it runs after every assertion).
    private(set) var bodyID: SyntaxIdentifier?

    /// Resolves every local of `body` and numbers the bindings in declaration order.
    static func resolve(in body: some SyntaxProtocol) -> Self {
        let resolver = LocalScopeResolver()
        resolver.walk(body)
        var table = resolver.table
        table.bodyID = body.id
        table.dropMutationsAfterLastUse()
        table.assignIDs()
        return table
    }

    /// The placeholder for the binding with `id`, used inside `closures` closures of the text and,
    /// when `mutations` is given, after only that many of the binding's mutations (`⟨id~m⟩`, D12).
    static func placeholder(_ id: Int, closures: Int = 0, mutations: Int? = nil) -> String {
        let count = mutations.map { "~\($0)" } ?? ""
        return closures == 0 ? "⟨\(id)\(count)⟩" : "⟨\(id)\(count)@\(closures)⟩"
    }

    // MARK: Building (used by the resolver)

    mutating func declare(_ binding: LocalBinding, token: TokenSyntax? = nil) -> Int {
        bindings.append(binding)
        if let token {
            declarations[token.id] = bindings.count - 1
        }
        return bindings.count - 1
    }

    mutating func recordUse(_ token: TokenSyntax, of binding: Int) {
        uses[token.id] = binding
        useTokens[binding, default: []].append(token)
    }

    mutating func recordMutation(_ mutation: LocalMutation, of binding: Int) {
        bindings[binding].mutations.append(mutation)
    }

    mutating func recordClosure(_ closure: ClosureExprSyntax, parameterCount: Int) {
        closureParameterCounts[closure.id] = parameterCount
        if let site = LocalBindingSyntax.callSite(of: closure) {
            closureCallSites[closure.id] = site
        }
    }

    mutating func recordSelfReference(_ token: TokenSyntax, of function: SyntaxIdentifier) {
        selfReferences[token.id] = function
    }

    // MARK: Reading

    /// The placeholder a use of `token` reads as in the canonical text of `root`, or `nil` when
    /// `token` is not a use of a local. D12: the placeholder counts the closures inside `root`
    /// that enclose the use.
    ///
    /// D12: a use of a binding after only some of its mutations reads `⟨id~m⟩`, so moving a
    /// mutation across an assertion changes what the assertion reads.
    func useText(for token: TokenSyntax, root: some SyntaxProtocol) -> String? {
        guard let binding = uses[token.id] else {
            return nil
        }
        let total = valueMutations(of: binding).count
        let before = mutationsBefore(token, of: binding)
        return Self.placeholder(
            ids[binding],
            closures: Self.enclosingClosures(of: token, through: Syntax(root)).count,
            mutations: before < total ? before : nil
        )
    }

    /// D12: the mutations that change the value of the binding at `index`: all of them, except
    /// that an uninitialised binding with exactly one plain assignment stands for that value.
    func valueMutations(of index: Int) -> [LocalMutation] {
        let local = bindings[index]
        if case .uninitialised = local.source, local.mutations.count == 1,
           let assigned = local.mutations[0].assignedValue, !assigned.isEmpty {
            return []
        }
        return local.mutations
    }

    /// D12: how many of ``valueMutations(of:)`` of the binding at `index` the use at `token` sees:
    /// those that take effect before it (``effectivePosition(of:)``), and those later in a loop
    /// body that also holds the use when the binding outlives an iteration (the next iteration
    /// sees them, ``isLoopCarried(_:to:of:)``).
    func mutationsBefore(_ token: TokenSyntax, of index: Int) -> Int {
        valueMutations(of: index).count { mutation in
            let isBefore = effectivePosition(of: mutation.node).map { $0 < token.position } ?? false
            return isBefore || isLoopCarried(mutation.node, to: Syntax(token), of: index)
        }
    }

    /// D12: the id and the number of value mutations before it, for a use at `token`.
    func useState(of token: TokenSyntax) -> (id: Int, mutations: Int)? {
        uses[token.id].map { (ids[$0], mutationsBefore(token, of: $0)) }
    }

    /// D12: how a use of a nested function's parameter reads inside that function's own
    /// definition (`root` is a part of the function declaration, or contains it):
    /// `fparam#depth.index`, with depth counted from the outermost function declaration up from
    /// `root`, so renaming a parameter does not change the definition. `nil` elsewhere.
    func functionParameterText(for token: TokenSyntax, root: some SyntaxProtocol) -> String? {
        guard let binding = uses[token.id],
              case let .functionParameter(owner, _, position) = bindings[binding].source,
              let depth = Self.functionDepth(of: owner, above: token, root: root) else {
            return nil
        }
        return "fparam#\(depth).\(position)"
    }

    /// D12: how a nested function's own name inside its body reads: `fself#depth` inside the
    /// function's own definition (depth as for ``functionParameterText(for:root:)``), so renaming
    /// a recursive function is no change; the function's placeholder elsewhere.
    func selfReferenceText(for token: TokenSyntax, root: some SyntaxProtocol) -> String? {
        guard let function = selfReferences[token.id] else {
            return nil
        }
        if let depth = Self.functionDepth(of: function, above: token, root: root) {
            return "fself#\(depth)"
        }
        let binding = bindings.indices.first { index in
            if case let .function(declaration) = bindings[index].source {
                return declaration.id == function
            }
            return false
        }
        let closures = Self.enclosingClosures(of: token, through: Syntax(root)).count
        return binding.map { Self.placeholder(ids[$0], closures: closures) }
    }

    /// The id of the binding a use at `token` refers to; `nil` for a token that is not a use.
    func bindingID(forUse token: TokenSyntax) -> Int? {
        uses[token.id].map { ids[$0] }
    }

    /// D12: how a closure parameter used at `token` (a use of a named parameter, or `$n`) reads
    /// in the canonical text of `root` when its closure is inside `root`: `$depth.index`, with
    /// depth counted from the outermost closure inside `root` (1), so the parameters of nested
    /// closures differ while a named parameter and `$0` of one closure are equal. `nil` when
    /// `token` is neither, or its closure encloses `root` (it is then a placeholder).
    func closureParameterText(for token: TokenSyntax, root: some SyntaxProtocol) -> String? {
        let closure: SyntaxIdentifier
        let index: Int
        if case .dollarIdentifier = token.tokenKind {
            guard let number = Int(token.text.dropFirst()),
                  let innermost = Self.enclosingClosures(of: token).first else {
                return nil
            }
            closure = innermost
            index = number
        } else if let binding = uses[token.id],
                  case let .closureParameter(owner, _, position) = bindings[binding].source {
            closure = owner
            index = position
        } else {
            return nil
        }
        let insideRoot = Self.enclosingClosures(of: token, through: Syntax(root))
        return insideRoot.firstIndex(of: closure).map { "$\(insideRoot.count - $0).\(index)" }
    }

    /// How the declaring name of a binding reads when a canonical text contains it (a closure
    /// or a nested declaration inside a subject): `local`, so a rename there is no change.
    func declarationText(for token: TokenSyntax) -> String? {
        declarations[token.id] == nil ? nil : "local"
    }

    /// The token of each use of the binding with `id`.
    func useTokens(ofID id: Int) -> [TokenSyntax] {
        ids.firstIndex(of: id).flatMap { useTokens[$0] } ?? []
    }

    /// How many uses each binding id has.
    func useCounts() -> [Int: Int] {
        var counts: [Int: Int] = [:]
        for index in uses.values {
            counts[ids[index], default: 0] += 1
        }
        return counts
    }

    // MARK: Private

    /// The closures enclosing `token`, innermost first; with `root`, only those inside `root`
    /// (including `root` itself).
    static func enclosingClosures(
        of token: TokenSyntax,
        through root: Syntax? = nil
    ) -> [SyntaxIdentifier] {
        var closures: [SyntaxIdentifier] = []
        var node = token.parent
        while let current = node {
            if current.is(ClosureExprSyntax.self) {
                closures.append(current.id)
            }
            if current.id == root?.id {
                break
            }
            node = current.parent
        }
        return closures
    }

    /// The depth of the function declaration `owner` among the declarations enclosing `token`
    /// up to `root`'s parent, counted from the outermost (1); `nil` when it is not among them.
    private static func functionDepth(
        of owner: SyntaxIdentifier,
        above token: TokenSyntax,
        root: some SyntaxProtocol
    ) -> Int? {
        var functions: [SyntaxIdentifier] = []
        var node = token.parent
        let limit = root.parent?.id ?? root.id
        while let current = node {
            if current.is(FunctionDeclSyntax.self) {
                functions.append(current.id)
            }
            if current.id == limit {
                break
            }
            node = current.parent
        }
        return functions.firstIndex(of: owner).map { functions.count - $0 }
    }

    /// D12: a mutation after every use of its binding changes nothing an assertion reads, so it
    /// is dropped. A use inside one of the binding's own mutations (`x` in `x = x + 1` or
    /// `x.stop()`) does not count, unless a closure lies between them or the mutation is part of
    /// an assertion (`#expect(x.contains(y))` reads `x`). A mutation in a `defer` is placed at the
    /// end of the block holding the `defer`, and dropped when that block is the test body; one
    /// later in a loop body that also holds a use is kept when the binding is declared outside
    /// that loop (D12). The rest are kept in the order they take effect.
    private mutating func dropMutationsAfterLastUse() {
        for index in bindings.indices where !bindings[index].mutations.isEmpty {
            let ownMutations = bindings[index].mutations.map(\.node).filter { !Self.isInsideAssertion($0) }
            let readingUses = (useTokens[index] ?? []).filter { token in
                !ownMutations.contains { Self.isPlainUse(token, inside: $0) }
            }
            let lastUse = readingUses.map(\.position).max()
            let kept = bindings[index].mutations.compactMap { mutation -> (LocalMutation, AbsolutePosition)? in
                guard let effective = effectivePosition(of: mutation.node), let lastUse else {
                    return nil
                }
                let isSeen = effective < lastUse
                    || readingUses.contains { isLoopCarried(mutation.node, to: Syntax($0), of: index) }
                return isSeen ? (mutation, effective) : nil
            }
            let ordered = kept.enumerated().sorted { lhs, rhs in
                lhs.element.1 == rhs.element.1 ? lhs.offset < rhs.offset : lhs.element.1 < rhs.element.1
            }
            bindings[index].mutations = ordered.map(\.element.0)
        }
    }

    /// `node` is an assertion or sits inside one.
    private static func isInsideAssertion(_ node: Syntax) -> Bool {
        var current: Syntax? = node
        while let candidate = current {
            if AssertionRecognizer.isAssertion(candidate) {
                return true
            }
            if candidate.is(CodeBlockItemSyntax.self) || candidate.is(ClosureExprSyntax.self) {
                return false
            }
            current = candidate.parent
        }
        return false
    }

    /// `token` sits inside `mutation` without a closure in between (`x` in `x = x + 1`).
    private static func isPlainUse(_ token: TokenSyntax, inside mutation: Syntax) -> Bool {
        guard mutation.position <= token.position, token.position < mutation.endPosition else {
            return false
        }
        var node = token.parent
        while let current = node, current.id != mutation.id {
            if current.is(ClosureExprSyntax.self) {
                return false
            }
            node = current.parent
        }
        return true
    }

    private mutating func assignIDs() {
        let order = bindings.indices.sorted { lhs, rhs in
            bindings[lhs].position == bindings[rhs].position
                ? lhs < rhs
                : bindings[lhs].position < bindings[rhs].position
        }
        ids = Array(repeating: 0, count: bindings.count)
        for (id, index) in order.enumerated() {
            ids[index] = id
        }
    }
}
