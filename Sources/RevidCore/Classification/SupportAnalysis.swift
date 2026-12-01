/// What may reach each test without being in its body, per test-target module (CL-2).
///
/// Target-level over-approximation: anything that changed in a target's support marks
/// every test in that target (CL-2). `--support-scope callgraph` (SW-14) is not built.
struct SupportAnalysis {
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

    private var causesByModule: [String: Set<SupportCause>] = [:]

    init(base: InventorySnapshot, head: InventorySnapshot, changedPaths: [ChangedPath]) {
        addPathCauses(changedPaths, testModules: Set((base.entries + head.entries).map(\.key.module)))
        addSupportItemCauses(base: base, head: head)
        addManifestCauses(changedPaths, base: base, head: head)
    }

    /// The causes for a row in `module`, plus the row's own trait cause; deduplicated
    /// and sorted (NFR-1).
    func causes(module: String, trait: SupportCause? = nil) -> [SupportCause] {
        var causes = causesByModule[module] ?? []
        if let trait { causes.insert(trait) }
        return causes.sorted()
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
    /// SW-10, D19: a `test-support` path is cause `helper` for every test module that depends
    /// on its target (`dependentTestModules`), and for its own module when that module has
    /// tests at either revision.
    private mutating func addPathCauses(_ changedPaths: [ChangedPath], testModules: Set<String>) {
        for path in changedPaths {
            switch path.pathClass {
            case .resourceOrSnapshot:
                for module in path.module.map({ [$0] }) ?? path.dependentTestModules {
                    causesByModule[module, default: []].insert(SupportCause(kind: .resource, path: path.path))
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

    /// D9: the multiset of support items per module, compared without file. Each differing
    /// item gives cause `helper` with its file. Items no test present on both sides can reach
    /// are left out first (``SupportItemReach``): items of a type (or extension) with no declaration
    /// at the other revision, suite attributes included, and `private` / `fileprivate` items
    /// in a file that exists on only one side.
    private mutating func addSupportItemCauses(base: InventorySnapshot, head: InventorySnapshot) {
        let reach = SupportItemReach(base: base, head: head)
        let baseGroups = Dictionary(grouping: reach.countedBaseItems, by: ItemSignature.init)
        let headGroups = Dictionary(grouping: reach.countedHeadItems, by: ItemSignature.init)
        for signature in Set(baseGroups.keys).union(headGroups.keys) {
            let baseFiles = (baseGroups[signature] ?? []).map(\.file)
            let headFiles = (headGroups[signature] ?? []).map(\.file)
            guard baseFiles.count != headFiles.count else { continue }
            let differing = baseFiles.removingOccurrences(of: headFiles) + headFiles.removingOccurrences(of: baseFiles)
            for file in differing {
                causesByModule[signature.module, default: []].insert(SupportCause(kind: .helper, path: file))
            }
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
