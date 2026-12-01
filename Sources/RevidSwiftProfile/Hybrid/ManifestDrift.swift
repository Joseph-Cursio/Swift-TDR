/// SW-9: which hybrid cells the two manifests allow. v1 never splices declarations: a
/// difference gates the targets it can reach.
struct ManifestDrift: Hashable, Sendable {
    /// Reasons every hybrid cell is HARNESS-INCOMPATIBLE (package-level differences, or a
    /// manifest whose targets cannot be read statically), sorted. Empty when none.
    var packageLevel: [String]
    /// Test and test-support targets whose hybrid cells are HARNESS-INCOMPATIBLE, with why.
    var gated: [String: String]

    init(base: SwiftPackageSide, head: SwiftPackageSide) {
        packageLevel = []
        gated = [:]
        guard let baseText = base.manifest, let headText = head.manifest else {
            packageLevel = ["a revision has no manifest"]
            return
        }
        let (old, new) = (ManifestDigest(baseText), ManifestDigest(headText))
        guard old.isStatic, new.isStatic else {
            packageLevel = ["the manifest is not static (D19), so the targets' roots are unknown"]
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
        packageLevel = reasons
        guard reasons.isEmpty else {
            return
        }
        gated = Self.targetGates(old: old, new: new, base: PackageTargets(base), head: PackageTargets(head))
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
            } else if was.root != now.root {
                gates[name] = "root"
            } else if base.overlapsProduction(was.root) || head.overlapsProduction(now.root) {
                gates[name] = "overlay"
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
