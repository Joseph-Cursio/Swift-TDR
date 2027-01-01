/// SW-9: which hybrid cells the two manifests allow. v1 never splices declarations: a
/// difference gates the targets it can reach.
///
/// E86: a manifest that is not static but is the same text at both revisions declares the
/// same targets at both, so it gates nothing at package level; its targets are compared on the
/// convention layout both revisions share (``PackageTargets``), so a test directory present at
/// one revision only is still `target-missing`, and a gated declared support target gates every
/// convention test target. A manifest that reads files (``FileReadFinder``) may declare targets
/// from the swapped tree, so every hybrid cell is gated even then.
///
/// E91: "static" is one notion, ``ManifestDigest/isStatic``, the layout's: when both revisions'
/// targets were read, they are compared per target (SW-9) whatever the manifest reads from the
/// environment, and a manifest that reads files is not comparable whether its targets were read
/// or not.
struct ManifestDrift: Hashable, Sendable {
    /// Reasons every hybrid cell is HARNESS-INCOMPATIBLE (package-level differences, or a
    /// manifest whose targets cannot be compared), sorted. Empty when none.
    var packageLevel: [String]
    /// The arms' status detail when ``packageLevel`` is not empty: "package-level manifest
    /// difference" only for a difference.
    var packageLevelDetail: String?
    /// Test and test-support targets whose hybrid cells are HARNESS-INCOMPATIBLE, with why.
    var gated: [String: String]
    /// E86: the manifest is not static and the same at both revisions, so the targets were
    /// compared on the convention layout.
    var unreadButUnchanged = false

    /// E86: the reason when a manifest that is not static changed.
    static let changedDynamic = "the manifest is not static (D19) and changed, so its declarations cannot be compared"
    /// E86, E91: the reason when a manifest reads files (unchanged, or with its targets read).
    static let readsFiles = "the manifest reads files, so its declarations may follow the swapped tree (D19)"

    init(base: SwiftPackageSide, head: SwiftPackageSide) {
        packageLevel = []
        gated = [:]
        guard let baseText = base.manifest, let headText = head.manifest else {
            setPackageLevel(["a revision has no manifest"], difference: true)
            return
        }
        let (old, new) = (ManifestDigest(baseText), ManifestDigest(headText))
        guard old.isStatic, new.isStatic else {
            guard baseText == headText else {
                setPackageLevel([Self.changedDynamic], difference: true)
                return
            }
            guard !old.readsFiles else {
                setPackageLevel([Self.readsFiles], difference: false)
                return
            }
            unreadButUnchanged = true
            gated = Self.targetGates(old: old, new: new, base: PackageTargets(base), head: PackageTargets(head))
            return
        }
        // E91: the targets were read, but what the manifest declares may still follow the tree.
        guard !old.readsFiles, !new.readsFiles else {
            setPackageLevel([Self.readsFiles], difference: false)
            return
        }
        var reasons: [String] = []
        if old.toolsVersion != new.toolsVersion {
            reasons.append("tools version")
        }
        let labels = Set(old.packageArguments.keys).union(new.packageArguments.keys)
        reasons += labels.filter { old.packageArguments[$0] != new.packageArguments[$0] }.sorted()
        if old.outside != new.outside {
            reasons.append("code outside Package(...)")
        }
        guard reasons.isEmpty else {
            setPackageLevel(reasons, difference: true)
            return
        }
        gated = Self.targetGates(old: old, new: new, base: PackageTargets(base), head: PackageTargets(head))
    }

    /// Every hybrid cell is HARNESS-INCOMPATIBLE for `reasons`; `difference` says whether they
    /// are differences between the manifests (SW-9) or a manifest TD-Review cannot compare.
    private mutating func setPackageLevel(_ reasons: [String], difference: Bool) {
        packageLevel = reasons
        let joined = reasons.joined(separator: ", ")
        packageLevelDetail = difference
            ? "package-level manifest difference (SW-9): " + joined
            : "manifest not comparable (SW-9): " + joined
    }

    /// Per-target gates, then propagation along test-support edges of both revisions.
    private static func targetGates(
        old: ManifestDigest, new: ManifestDigest, base: PackageTargets, head: PackageTargets
    ) -> [String: String] {
        var gates: [String: String] = [:]
        let (oldSide, newSide) = (base.testSide, head.testSide)
        for name in Set(oldSide.keys).union(newSide.keys).sorted() {
            guard let was = oldSide[name], let now = newSide[name] else {
                gates[name] = "target-missing"
                continue
            }
            if was.kind != now.kind || old.targets[name] != new.targets[name] {
                gates[name] = "target-declaration"
            } else if let root = PackageTargets.swapRoot(was, now) {
                if base.overlapsProduction(root) || head.overlapsProduction(root) {
                    gates[name] = "overlay"
                }
            } else {
                gates[name] = "root"
            }
        }
        // Dependents are transitive (D19), so one pass reaches every test target behind a gated
        // support target.
        for support in gates.keys.filter({ base.support[$0] != nil || head.support[$0] != nil }).sorted() {
            let dependents = Set(base.support[support]?.dependentTestModules ?? [])
                .union(head.support[support]?.dependentTestModules ?? [])
            for dependent in dependents.sorted() where gates[dependent] == nil {
                gates[dependent] = "support-declaration"
            }
        }
        // A support target every one of whose test targets is gated is not swapped either: it
        // may depend on a gated support target, and nothing would run it.
        for (name, target) in base.support.merging(head.support, uniquingKeysWith: { first, _ in first })
            where gates[name] == nil {
            let dependents = Set(target.dependentTestModules)
                .union(base.support[name]?.dependentTestModules ?? [])
                .union(head.support[name]?.dependentTestModules ?? [])
            if !dependents.isEmpty, dependents.allSatisfy({ gates[$0] != nil }) {
                gates[name] = "support-declaration"
            }
        }
        return gates
    }
}
