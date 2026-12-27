/// EX-4: where repair may exclude units in one workspace state, and which targets it builds
/// alone: in a pure arm every test and test-support target; in a hybrid the swapped ones.
struct RepairScope: Hashable, Sendable {
    /// Test targets by name, with their roots.
    var testTargets: [String: String]
    /// Test-support targets by root, with the test targets that depend on them.
    var supportDependents: [String: [String]]
    /// Roots of the other targets: one inside a test target's root (`Tests/TestKit`) keeps its files.
    var productionRoots: [String]

    init(testTargets: [String: String], supportDependents: [String: [String]], productionRoots: [String] = []) {
        self.testTargets = testTargets
        self.supportDependents = supportDependents
        self.productionRoots = productionRoots
    }

    /// Every target of `targets`, or only those named in `only`.
    init(_ targets: PackageTargets, only: Set<String>? = nil) {
        let included = { (name: String) in only?.contains(name) ?? true }
        testTargets = Dictionary(
            uniqueKeysWithValues: targets.tests.filter { included($0.key) }.map { ($0.key, $0.value.root) }
        )
        supportDependents = Dictionary(
            targets.support.filter { included($0.key) }.map { ($0.value.root, $0.value.dependentTestModules) }
        ) { first, _ in first }
        productionRoots = targets.productionRoots
    }

    var roots: [String] {
        (Array(testTargets.values) + Array(supportDependents.keys)).sorted()
    }

    /// Whether repair may exclude the package-relative `path`: a `.swift` file under a root, and not under a longer
    /// root of a production target.
    func isExcludable(_ path: String) -> Bool {
        func longest(_ roots: [String]) -> Int? {
            roots.filter { path.hasPrefix($0 + "/") }.map(\.count).max()
        }
        guard path.hasSuffix(".swift"), let own = longest(roots) else { return false }
        return own >= longest(productionRoots) ?? 0
    }

    /// The test targets that depend on the support target holding `path`, if it is in one.
    func dependents(ofSupportFile path: String) -> [String] {
        supportDependents.first { path.hasPrefix($0.key + "/") }?.value ?? []
    }
}
