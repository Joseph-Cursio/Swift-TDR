import TDReviewCore

/// EX-3, SW-8: how a hybrid workspace is made from the production revision's workspace and the
/// other revision's test tree. All paths are relative to the package root.
struct OverlayPlan: Hashable, Sendable {
    /// Roots of the non-gated test and test-support targets both revisions declare alike
    /// (``PackageTargets/swapRoot(_:_:)``): deleted, then written from the test revision.
    var swapRoots: [String]
    /// Files under `Tests/` that belong to no target at either revision, and declared snapshots
    /// outside every test and test-support target (CF-1, E59): deleted, then the test revision's
    /// written.
    var loosePaths: [String]
    /// Roots of targets the production manifest declares whose sources must not build in the
    /// hybrid (gated, or absent from the test revision).
    var emptiedRoots: [String]
    /// The `.swift` files those targets own, emptied in the hybrid: under an emptied root and
    /// not under a longer root of another target (a production target nested in it, say).
    var emptiedFiles: [String]
    /// Directories the production manifest declares (roots and resource paths) that must exist.
    var requiredDirectories: [String]
    /// The gated targets, with why.
    var gated: [String: String]
    /// Names of the swapped targets, the units repair may exclude in (EX-4).
    var swappedTargets: [String]

    init(production: SwiftPackageSide, tests: SwiftPackageSide, gated: [String: String]) {
        let (made, from) = (PackageTargets(production), PackageTargets(tests))
        var roots: [String] = []
        var swapped: [String] = []
        var emptied: [String] = []
        // The targets as the hybrid holds them: a swapped one is where the test revision has it (D26).
        var held: [SwiftPackageTarget] = []
        for (name, target) in made.testSide.sorted(by: { $0.key < $1.key }) {
            if gated[name] == nil, let other = from.testSide[name],
               let root = PackageTargets.swapRoot(target, other) {
                roots.append(root)
                swapped.append(name)
                held.append(other.root == target.root ? target : other)
            } else {
                emptied.append(target.root)
                held.append(target)
            }
        }
        swapRoots = roots
        swappedTargets = swapped
        emptiedRoots = emptied
        let allRoots = made.testSide.values.map(\.root) + from.testSide.values.map(\.root)
            + made.productionRoots + from.productionRoots
        let inSomeTarget = { (path: String) in allRoots.contains { path == $0 || path.hasPrefix($0 + "/") } }
        let testRoots = made.testSide.values.map(\.root) + from.testSide.values.map(\.root)
        let inTestSide = { (path: String) in testRoots.contains { path == $0 || path.hasPrefix($0 + "/") } }
        let declarations = production.layout.declarations
        loosePaths = Set(production.paths + tests.paths)
            .filter { path in
                let loose = path.hasPrefix("Tests/") && !inSomeTarget(path)
                return loose || (declarations.isSnapshot(path) && !inTestSide(path))
            }
            .sorted()
        requiredDirectories = held.flatMap { [$0.root] + $0.resources }.sorted()
        let ownerRoots = made.testSide.values.map(\.root) + made.productionRoots
        emptiedFiles = production.paths.filter { path in
            guard path.hasSuffix(".swift") else { return false }
            let owner = ownerRoots.filter { path.hasPrefix($0 + "/") }.max { $0.count < $1.count }
            return owner.map(emptied.contains) ?? false
        }
        var allGated = gated
        for name in from.testSide.keys where made.testSide[name] == nil && allGated[name] == nil {
            allGated[name] = "target-missing"
        }
        self.gated = allGated
    }

    /// The report's summary of the plan.
    var summary: OverlaySummary {
        OverlaySummary(
            swapped: swapRoots,
            loosePaths: loosePaths.count,
            emptied: emptiedRoots,
            gated: gated.map { GatedTarget(name: $0.key, reason: $0.value) }
        )
    }
}
