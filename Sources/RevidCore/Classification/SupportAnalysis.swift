/// What may reach each test without being in its body, per test-target module (CL-2).
///
/// By default (`SupportScope.target`), anything that changed in a target's support marks
/// every test in that target (CL-2's over-approximation). With `--support-scope callgraph`
/// (SW-14), a changed named support item marks only the rows whose base or head context
/// members name it, and a changed resource only the rows that name it by literal or read a
/// computed name (``ContextMember/anyResource``), when some test of the module names it by
/// literal (E79). Manifest changes, SW-10 test-support paths, resources no
/// test names by literal and items that declare no name still mark the whole target, so a
/// missed helper cannot hide S1/S3.
struct SupportAnalysis {
    /// A cause the context members can narrow (CL-2, SW-14): the members of the changed item,
    /// or the changed resource's path.
    private enum Reach: Hashable {
        case members(Set<String>)
        case resource(path: String)

        func isReached(by members: Set<String>) -> Bool {
            switch self {
            case let .members(names):
                !names.isDisjoint(with: members)

            case let .resource(path):
                members.contains { ContextMember.resourceMember($0, mayRead: path) }
            }
        }
    }

    private struct NarrowableCause: Hashable {
        var cause: SupportCause
        var reach: Reach
    }

    /// The causes of one row and whether the call graph left any out (CL-2).
    struct RowCauses {
        var causes: [SupportCause]
        var narrowed: Bool
        /// E125: `causes` are only what the test reaches now and didn't (``SupportReachChange``).
        var isReachOnly = false
    }

    /// A support item without its file: moving a helper between files of one target is
    /// not a change (D9).
    struct ItemSignature: Hashable {
        var module: String
        var kind: SupportItem.Kind
        var suitePath: [String]
        var text: String

        init(_ item: SupportItem) {
            module = item.module
            kind = item.kind
            suitePath = item.suitePath
            text = item.text
        }
    }

    let scope: SupportScope
    /// Causes that mark every test of the module whatever the scope.
    private var causesByModule: [String: Set<SupportCause>] = [:]
    /// Causes `callgraph` narrows to the rows whose context members reach them.
    private var narrowableByModule: [String: Set<NarrowableCause>] = [:]
    /// SW-14: per module, the `resource:` members of its tests at either revision.
    private let resourceMembers: [String: Set<String>]
    /// SW-10: the changed files of test-support targets.

    init(
        base: InventorySnapshot,
        head: InventorySnapshot,
        pairs: [TestMatcher.Pair],
        changedPaths: [ChangedPath],
        scope: SupportScope = .target
    ) {
        self.scope = scope
        var readers: [String: Set<String>] = [:]
        for entry in base.entries + head.entries {
            for member in entry.contextMembers where ContextMember.isResource(member) {
                readers[entry.key.module, default: []].insert(member)
            }
        }
        resourceMembers = readers
        addPathCauses(changedPaths, testModules: Set((base.entries + head.entries).map(\.key.module)))
        addSupportItemCauses(base: base, head: head, pairs: pairs)
        addManifestCauses(changedPaths, base: base, head: head)
    }

    /// The causes for a row in `module`, plus the row's `own` (its traits and imports); deduplicated
    /// and sorted (NFR-1). Under `callgraph`, a narrowable cause counts only when `members`
    /// (the row's base and head context members) reach it; `narrowed` says one was left out. `reach`
    /// (``SupportReachChange``) counts only when nothing else marks the row: a helper that changed can itself reach
    /// other declarations than before, and those are no causes of their own.
    func causes(
        module: String, members: Set<String> = [], own: [SupportCause] = [], reach: Set<SupportCause> = []
    ) -> RowCauses {
        let causes = (causesByModule[module] ?? []).union(own)
        let narrowable = narrowableByModule[module] ?? []
        let all = causes.union(narrowable.map(\.cause))
        guard scope == .callgraph else {
            return RowCauses(
                causes: (all.isEmpty ? reach : all).sorted(), narrowed: false,
                isReachOnly: all.isEmpty && !reach.isEmpty
            )
        }
        let kept = causes.union(narrowable.filter { $0.reach.isReached(by: members) }.map(\.cause))
        return RowCauses(
            causes: (kept.isEmpty ? reach : kept).sorted(), narrowed: kept.count < all.count,
            isReachOnly: kept.isEmpty && !reach.isEmpty
        )
    }

    /// D7: traits that differ between base and head make that one test Support-affected,
    /// with its head file as the cause. `traits` holds silencing traits too, so a changed
    /// `.enabled(if:)` condition or a removed `.disabled` is a cause; an added silence
    /// marker still reads Silenced first (D3, D4). Order is not a change.
    static func traitCause(base: InventoryEntry, head: InventoryEntry) -> SupportCause? {
        base.traits.sorted() == head.traits.sorted() ? nil : SupportCause(kind: .trait, path: head.file)
    }

    /// D11, SW-9: `Package.swift` or a version-specific `Package@swift-*.swift`
    /// manifest. `Package.resolved` is a manifest path but not a manifest.
    static func isPackageManifest(_ path: ChangedPath) -> Bool {
        guard path.pathClass == .manifest else { return false }
        let name = path.path.split(separator: "/").last.map(String.init) ?? path.path
        if name == "Package.swift" { return true }
        let prefix = "Package@swift-"
        let suffix = ".swift"
        return name.count >= prefix.count + suffix.count && name.hasPrefix(prefix) && name.hasSuffix(suffix)
    }

    /// D10: a changed non-Swift file under a test target is cause `resource`; a declared snapshot
    /// outside every test target (CF-1, E59) is cause `resource` for every module it names.
    /// SW-14: the cause is narrowable in a module where some test names the file by literal; it
    /// then still reaches every row whose call graph reads a computed name (E79).
    /// SW-10, D19: a `test-support` path is cause `helper` for every test module that depends
    /// on its target (`dependentTestModules`), and for its own module when that module has
    /// tests at either revision.
    private mutating func addPathCauses(_ changedPaths: [ChangedPath], testModules: Set<String>) {
        for path in changedPaths {
            switch path.pathClass {
            case .resourceOrSnapshot:
                for module in path.module.map({ [$0] }) ?? path.dependentTestModules {
                    let cause = SupportCause(kind: .resource, path: path.path)
                    let named = (resourceMembers[module] ?? []).contains {
                        ContextMember.resourceMember($0, names: path.path)
                    }
                    if named {
                        narrowableByModule[module, default: []].insert(
                            NarrowableCause(cause: cause, reach: .resource(path: path.path))
                        )
                    } else {
                        causesByModule[module, default: []].insert(cause)
                    }
                }

            case .testSupport:
                var modules = path.dependentTestModules
                if let module = path.module, testModules.contains(module) {
                    modules.append(module)
                }
                for module in modules {
                    causesByModule[module, default: []].insert(SupportCause(kind: .helper, path: path.path))
                }

            default:
                break
            }
        }
    }

    /// D9: the multiset of support items per module, compared without file. Each differing item gives cause
    /// `helper` with its file, in its own module or, for one gone with a suite or file that moved to another target,
    /// where its tests went (``SupportItemReach/modules(reachingBase:in:)``). Items no test present on both sides can
    /// reach are left out first (``SupportItemReach``): items of a test suite with no declaration and no matched test
    /// at the other revision, suite attributes included, and `private` / `fileprivate` items in a file that exists on
    /// only one side. SW-14: an item that declares a name is narrowable to the rows whose members name it
    /// (``ContextMember/members(of:)``).
    private mutating func addSupportItemCauses(
        base: InventorySnapshot, head: InventorySnapshot, pairs: [TestMatcher.Pair]
    ) {
        let reach = SupportItemReach(base: base, head: head, pairs: pairs)
        let baseGroups = Dictionary(grouping: reach.countedBaseItems, by: ItemSignature.init)
        let headGroups = Dictionary(grouping: reach.countedHeadItems, by: ItemSignature.init)
        let imports = ImportChanges(base: base, head: head)
        addImportCauses(baseGroups, headGroups, changes: imports)
        for change in imports.exported {
            causesByModule[change.target, default: []].insert(change.cause)
        }
        for signature in Set(baseGroups.keys).union(headGroups.keys) {
            let baseItems = baseGroups[signature] ?? []
            let headItems = headGroups[signature] ?? []
            guard baseItems.count != headItems.count else { continue }
            let baseFiles = baseItems.map(\.file)
            let headFiles = headItems.map(\.file)
            let removed = baseFiles.removingOccurrences(of: headFiles)
            let added = headFiles.removingOccurrences(of: baseFiles)
            let members = (baseItems + headItems).first.map(ContextMember.members(of:)) ?? []
            for file in removed where !reach.isCopied(signature, in: file, atHead: false) {
                for module in reach.modules(reachingBase: signature, in: file) {
                    addHelperCause(file, module: module, members: members)
                }
            }
            for file in added where !reach.isCopied(signature, in: file, atHead: true) {
                addHelperCause(file, module: signature.module, members: members)
            }
        }
    }

    /// E146: an unchanged support item whose file now imports another module may do something else, for every test that
    /// may use it. A `private` one is left out: only its own file's tests use it, and they have the cause themselves.
    private mutating func addImportCauses(
        _ baseGroups: [ItemSignature: [SupportItem]],
        _ headGroups: [ItemSignature: [SupportItem]],
        changes: ImportChanges
    ) {
        for (signature, headItems) in headGroups
        where signature.kind == .declaration && !SupportItemReach.isFilePrivate(signature.text) {
            let baseFiles = (baseGroups[signature] ?? []).map(\.file)
            let left = baseFiles.removingOccurrences(of: headItems.map(\.file))
            for headItem in headItems {
                // It stayed in its file, or came from one that no longer has it.
                let isMoved = !baseFiles.contains(headItem.file)
                let causes = (isMoved ? left : [headItem.file]).compactMap { file in
                    changes.cause(from: file, to: headItem.file, isMoved: isMoved)
                }
                if let cause = causes.first {
                    add(cause, module: signature.module, members: ContextMember.members(of: headItem))
                }
            }
        }
    }

    /// Cause `helper` with `file` for the rows of `module`, a head module; narrowable when the item has `members`.
    private mutating func addHelperCause(_ file: String, module: String, members: Set<String>) {
        add(SupportCause(kind: .helper, path: file), module: module, members: members)
    }

    private mutating func add(_ cause: SupportCause, module: String, members: Set<String>) {
        if members.isEmpty {
            causesByModule[module, default: []].insert(cause)
        } else {
            narrowableByModule[module, default: []].insert(NarrowableCause(cause: cause, reach: .members(members)))
        }
    }

    /// D11: any `Package.swift` change marks every module that has tests on either side.
    private mutating func addManifestCauses(
        _ changedPaths: [ChangedPath],
        base: InventorySnapshot,
        head: InventorySnapshot
    ) {
        let manifests = changedPaths.filter(Self.isPackageManifest)
        guard !manifests.isEmpty else { return }
        let modules = Set((base.entries + head.entries).map(\.key.module))
        for module in modules {
            for manifest in manifests {
                causesByModule[module, default: []].insert(SupportCause(kind: .manifest, path: manifest.path))
            }
        }
    }
}
