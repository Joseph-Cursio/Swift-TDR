import RevidCore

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
            let directories = Set(LayoutBuilder.sourceDirectories + LayoutBuilder.pluginDirectories)
            let roots = side.paths.compactMap { path -> String? in
                let parts = path.split(separator: "/", omittingEmptySubsequences: true)
                guard parts.count > 2, directories.contains(String(parts[0])) else { return nil }
                let root = "\(parts[0])/\(parts[1])"
                return supportRoots.contains(root) ? nil : root
            }
            self.productionRoots = Set(roots).sorted()
            return
        }
        tests = Dictionary(targets.filter { $0.kind == .test }.map { ($0.name, $0) }) { first, _ in first }
        support = Dictionary(targets.filter { $0.kind == .testSupport }.map { ($0.name, $0) }) { first, _ in first }
        productionRoots = targets.filter { ![.test, .testSupport].contains($0.kind) }.map(\.root).sorted()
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

    /// Whether `root` is inside a production root or holds one (EX-3's overlay check).
    func overlapsProduction(_ root: String) -> Bool {
        productionRoots.contains { other in
            root == other || root.hasPrefix(other + "/") || other.hasPrefix(root + "/")
        }
    }
}
