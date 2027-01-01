import TDReviewCore

/// SW-8, SW-10, EX-4: one revision's test and test-support targets and production roots, from
/// its static layout, or by SwiftPM convention (`Tests/<Name>/`, refined by D25's literal target calls)
/// when the manifest is not static.
struct PackageTargets: Hashable, Sendable {
    /// Test targets by name.
    var tests: [String: SwiftPackageTarget]
    /// Test-support targets (SW-10) by name.
    var support: [String: SwiftPackageTarget]
    /// Roots of every other target, sorted.
    var productionRoots: [String]
    /// The paths those targets exclude, sorted; none by convention.
    var productionExclusions: [String] = []

    init(_ side: SwiftPackageSide) {
        guard let targets = side.layout.targets else {
            // D25: the test targets are the modules the classification gives, each at the root of the
            // literal `.testTarget` call that holds it, else at `Tests/<Name>`.
            var found: [String: SwiftPackageTarget] = [:]
            for path in side.paths {
                let classified = side.layout.classify(path)
                guard classified.pathClass == .test, let name = classified.module else { continue }
                let root = side.layout.literalTargets.testTarget(holding: path)?.root ?? "Tests/\(name)"
                found[name] = SwiftPackageTarget(
                    name: name, kind: .test, root: root, excluded: [], dependentTestModules: []
                )
            }
            self.tests = found
            // CF-1 (E59): a declared support target is `<source dir>/<Name>`, the first that exists.
            // E86: no manifest says which test targets depend on it, so every convention test
            // target does, as in the classification (`SwiftPackageLayout.conventionTestModules`).
            let everyTest = found.keys.sorted()
            var declared: [String: SwiftPackageTarget] = [:]
            for name in side.layout.declarations.testSupport {
                let roots = LayoutBuilder.sourceDirectories.map { "\($0)/\(name)" }
                guard let root = roots.first(where: { root in side.paths.contains { $0.hasPrefix(root + "/") } }) else {
                    continue
                }
                declared[name] = SwiftPackageTarget(
                    name: name, kind: .testSupport, root: root, excluded: [], dependentTestModules: everyTest
                )
            }
            self.support = declared
            // E86: each convention target `<source dir>/<Name>` other than a declared support
            // target, so a declared support root does not read as overlapping production.
            let supportRoots = Set(declared.values.map(\.root))
            let roots = side.paths.compactMap { side.layout.conventionalSourceTarget(holding: $0)?.root }
            self.productionRoots = Set(roots).subtracting(supportRoots).sorted()
            return
        }
        tests = Dictionary(targets.filter { $0.kind == .test }.map { ($0.name, $0) }) { first, _ in first }
        support = Dictionary(targets.filter { $0.kind == .testSupport }.map { ($0.name, $0) }) { first, _ in first }
        let production = targets.filter { ![.test, .testSupport].contains($0.kind) }
        productionRoots = production.map(\.root).sorted()
        productionExclusions = Set(production.flatMap(\.excluded)).sorted()
    }

    /// Test and test-support targets by name.
    var testSide: [String: SwiftPackageTarget] {
        tests.merging(support) { test, _ in test }
    }

    /// The test or test-support target whose root holds `path`, if any (the longest root).
    func target(holding path: String) -> SwiftPackageTarget? {
        testSide.values
            .filter { path == $0.root || path.hasPrefix($0.root + "/") }
            .max { $0.root.count < $1.root.count }
    }

    /// Whether `root` is inside a production root or holds one (EX-3's overlay check). A root that the target around
    /// it excludes is not inside it (D26: tests kept in `Sources/KitTests` beside a `Kit` that takes `Sources/`).
    func overlapsProduction(_ root: String) -> Bool {
        productionRoots.contains { other in
            guard root.hasPrefix(other + "/") else { return root == other || other.hasPrefix(root + "/") }
            return !productionExclusions.contains { excluded in
                excluded.hasPrefix(other + "/") && (root == excluded || root.hasPrefix(excluded + "/"))
            }
        }
    }

    /// SW-8: the directory to swap for a target that both revisions declare alike, `made` in the production revision
    /// and `from` in the test revision: their one root. D26: a lone test target can move between `Tests/` and
    /// `Tests/<Name>/` with no change to the manifest, since SwiftPM finds its root in the tree; then all of `Tests/`.
    /// `nil` for any other two roots.
    static func swapRoot(_ made: SwiftPackageTarget, _ from: SwiftPackageTarget) -> String? {
        guard made.root != from.root else { return made.root }
        let places = ["Tests", "Tests/\(made.name)"]
        let isMove = made.kind == .test && from.kind == .test && made.name == from.name
            && places.contains(made.root) && places.contains(from.root)
        return isMove ? places[0] : nil
    }
}
