import TDReviewCore

/// EX-4: where repair may exclude units in one workspace state, and which targets it builds
/// alone: in a pure arm every test and test-support target; in a hybrid the swapped ones.
struct RepairScope: Hashable, Sendable {
    /// Test targets by name, with their roots.
    var testTargets: [String: String]
    /// Test-support targets by root, with the test targets that depend on them.
    var supportDependents: [String: [String]]
    /// Roots of the other targets: one inside a test target's root (`Tests/TestKit`) keeps its files.
    var productionRoots: [String]
    /// E145: the tests repair may leave out of their file, by file; a file without any is excluded whole.
    var tests: [String: [RepairTest]] = [:]

    init(testTargets: [String: String], supportDependents: [String: [String]], productionRoots: [String] = []) {
        self.testTargets = testTargets
        self.supportDependents = supportDependents
        self.productionRoots = productionRoots
    }

    /// Every target of `side`, or only those named in `only`, with the tests that may be left out.
    init(_ side: SwiftRevisionAnalysis.Side, only: Set<String>? = nil) {
        self.init(PackageTargets(side.package), only: only)
        tests = Dictionary(grouping: side.snapshot.entries, by: \.file).mapValues { $0.map(RepairTest.init) }
    }

    /// Every target of `targets`, or only those named in `only`; each file is excluded whole.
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

    /// E145: the scope with every file of `target` excluded whole; of every target when it is `nil`.
    func wholeFiles(of target: String? = nil) -> Self {
        var scope = self
        let root = target.flatMap { testTargets[$0] }
        scope.tests = target == nil ? [:] : tests.filter { file, _ in !(root.map { file.hasPrefix($0 + "/") } ?? true) }
        return scope
    }

    /// E145: the scope with `files` excluded whole.
    func wholeFiles(_ files: Set<String>) -> Self {
        var scope = self
        scope.tests = tests.filter { !files.contains($0.key) }
        return scope
    }

    /// E145: the scope with every file excluded whole that is another one too, through a symbolic link: a test left out
    /// of one would be gone from the other, whose target may not have that error. `realPath` resolves links.
    func sharedFilesWhole(_ realPath: (String) -> String) -> Self {
        let byRealPath = Dictionary(grouping: tests.keys, by: realPath)
        return wholeFiles(Set(byRealPath.values.filter { $0.count > 1 }.joined()))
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
