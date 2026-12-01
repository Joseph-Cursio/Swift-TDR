import RevidCore

/// SW-8, SW-10, EX-4: one revision's test and test-support targets and production roots, from
/// its static layout, or by SwiftPM convention (`Tests/<Name>/`) when the manifest is not static.
struct PackageTargets: Hashable, Sendable {
    /// Test targets by name.
    var tests: [String: SwiftPackageTarget]
    /// Test-support targets (SW-10) by name.
    var support: [String: SwiftPackageTarget]
    /// Roots of every other target, sorted.
    var productionRoots: [String]

    init(_ side: SwiftPackageSide) {
        guard let targets = side.layout.targets else {
            var found: [String: SwiftPackageTarget] = [:]
            for path in side.paths where path.hasPrefix("Tests/") && path.hasSuffix(".swift") {
                let parts = path.split(separator: "/")
                guard parts.count > 2 else { continue }
                let name = String(parts[1])
                found[name] = SwiftPackageTarget(
                    name: name, kind: .test, root: "Tests/\(name)", excluded: [], dependentTestModules: []
                )
            }
            self.tests = found
            // CF-1 (E59): a declared support target is `<source dir>/<Name>`, the first that exists.
            var declared: [String: SwiftPackageTarget] = [:]
            for name in side.layout.declarations.testSupport {
                let roots = LayoutBuilder.sourceDirectories.map { "\($0)/\(name)" }
                guard let root = roots.first(where: { root in side.paths.contains { $0.hasPrefix(root + "/") } }) else {
                    continue
                }
                declared[name] = SwiftPackageTarget(
                    name: name, kind: .testSupport, root: root, excluded: [], dependentTestModules: []
                )
            }
            self.support = declared
            self.productionRoots = LayoutBuilder.sourceDirectories.sorted()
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
