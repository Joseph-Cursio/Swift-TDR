/// Turns the targets a manifest declares into layout targets (D19, SW-10).
enum LayoutBuilder {
    /// SwiftPM's predefined directories for regular, executable and macro targets, in
    /// lookup order.
    static let sourceDirectories = ["Sources", "Source", "src", "srcs"]
    /// SwiftPM's predefined directories for test targets, in lookup order.
    static let testDirectories = ["Tests", "Sources", "Source", "src", "srcs"]
    /// SwiftPM's predefined directory for plugin targets.
    static let pluginDirectories = ["Plugins"]

    /// Layout targets for `manifest`, sorted by name, and the SW-10 disclosure when test-support
    /// targets could not be inferred (D19). `paths` (package-relative) pick the predefined
    /// directory the way SwiftPM does: the first one that exists, else the first in the list.
    /// Binary targets have no sources and are left out.
    static func targets(
        from manifest: DeclaredManifest,
        paths: [String],
        declaredSupport: [String] = []
    ) -> (targets: [SwiftPackageLayout.Target], disclosures: [String]) {
        let sourceTargets = manifest.targets.filter { $0.declaration != .binaryTarget }
        let testNames = Set(sourceTargets.filter { $0.declaration == .testTarget }.map(\.name))
        var support = testSupport(sourceTargets, testNames: testNames, productTargets: manifest.productTargets)
        let declared = declaredTestSupport(declaredSupport, targets: sourceTargets, inferred: support.dependents)
        support.dependents.merge(declared.dependents) { _, declared in declared }
        let topLevel = Set(paths.compactMap { $0.split(separator: "/", omittingEmptySubsequences: true).first })

        let targets = sourceTargets.map { target in
            let isTestSupport = support.dependents[target.name] != nil
            let directories = predefinedDirectories(for: target.declaration)
            let defaultParent = directories.first { topLevel.contains(Substring($0)) } ?? directories[0]
            let root = target.path.map(normalisedPath) ?? "\(defaultParent)/\(target.name)"
            return SwiftPackageLayout.Target(
                name: target.name,
                kind: kind(of: target.declaration, isTestSupport: isTestSupport),
                root: root,
                excluded: packagePaths(target.exclude, under: root),
                dependentTestModules: support.dependents[target.name] ?? [],
                resources: packagePaths(target.resources, under: root)
            )
        }
        .sorted { $0.name < $1.name }
        return (targets, (support.disclosure.map { [$0] } ?? []) + declared.disclosures)
    }

    /// CF-1, SW-10, OQ-2 (E59): the targets `.revid.yml` declares test support, each with the
    /// test targets that reach it through dependencies (inferred support targets and the other
    /// declared ones count as links); one no test target reaches marks every test target (CL-2
    /// over-approximates). Only a regular or system-library target can be declared; any other
    /// name is disclosed and ignored.
    static func declaredTestSupport(
        _ names: [String], targets: [DeclaredTarget], inferred: [String: [String]]
    ) -> (dependents: [String: [String]], disclosures: [String]) {
        guard !names.isEmpty else {
            return ([:], [])
        }
        let testNames = Set(targets.filter { $0.declaration == .testTarget }.map(\.name))
        var dependents: [String: Set<String>] = [:]
        for target in targets {
            for dependency in target.dependencies where dependency != target.name {
                dependents[dependency, default: []].insert(target.name)
            }
        }
        var result: [String: [String]] = [:]
        var disclosures: [String] = []
        let regular = Set(targets.filter { [.target, .systemLibrary].contains($0.declaration) }.map(\.name))
        let candidates = Set(inferred.keys).union(names.filter(regular.contains))
        for name in Set(names).sorted() {
            guard let target = targets.first(where: { $0.name == name }) else {
                disclosures.append("test_support names \(name), which the manifest does not declare (CF-1)")
                continue
            }
            guard regular.contains(name) else {
                disclosures.append("test_support names \(name), declared .\(target.declaration.rawValue); only a "
                    + ".target or .systemLibrary can be test support (CF-1)")
                continue
            }
            let reached = testTargets(
                reaching: name, dependents: dependents, candidates: candidates, testNames: testNames
            )
            result[name] = (reached.isEmpty ? testNames : reached).sorted()
        }
        if !result.isEmpty {
            disclosures.append("test support declared in .revid.yml (CF-1): "
                + result.keys.sorted().joined(separator: ", "))
        }
        return (result, disclosures)
    }

    /// Target-relative paths as normalised package-relative paths, without the root itself,
    /// deduplicated and sorted.
    private static func packagePaths(_ relative: [String], under root: String) -> [String] {
        let paths = relative
            .map { normalisedPath(root.isEmpty ? $0 : "\(root)/\($0)") }
            .filter { !$0.isEmpty }
        return Array(Set(paths)).sorted()
    }

    /// SW-10, D19: the test-support targets with their dependent test targets, or none with a
    /// disclosure when the manifest cannot tell the code under test from test helpers:
    /// - `products:` is not static (`productTargets` is `nil`): any target might be in a
    ///   product.
    /// - no product names a target and no executable target depends on a package target: no
    ///   target is known to be used outside the tests, so the code under test would read as
    ///   test-support.
    ///
    /// The disclosure is given only when inference would have marked a target test-support.
    static func testSupport(
        _ targets: [DeclaredTarget],
        testNames: Set<String>,
        productTargets: Set<String>?
    ) -> (dependents: [String: [String]], disclosure: String?) {
        let inferred = testSupportDependents(targets, testNames: testNames, productTargets: productTargets ?? [])
        guard !inferred.isEmpty else { return ([:], nil) }
        guard let productTargets else {
            return ([:], SwiftPackageLayout.productsNotStaticDisclosure)
        }
        let executableUsesTarget = targets.contains { target in
            target.declaration == .executableTarget && target.dependencies.contains { $0 != target.name }
        }
        if productTargets.isEmpty, !executableUsesTarget {
            return ([:], SwiftPackageLayout.testSupportNotInferredDisclosure)
        }
        return (inferred, nil)
    }

    /// The layout kind of a declared target.
    static func kind(of declaration: DeclaredTarget.Declaration, isTestSupport: Bool) -> SwiftPackageTarget.Kind {
        switch declaration {
        case .testTarget: .test
        case .executableTarget: .executable
        case .macro: .macro
        case .plugin: .plugin
        case .target, .systemLibrary, .binaryTarget: isTestSupport ? .testSupport : .regular
        }
    }

    /// Where SwiftPM looks for a target of this declaration that has no `path:`.
    static func predefinedDirectories(for declaration: DeclaredTarget.Declaration) -> [String] {
        switch declaration {
        case .testTarget: testDirectories
        case .plugin: pluginDirectories
        case .target, .executableTarget, .macro, .systemLibrary, .binaryTarget: sourceDirectories
        }
    }

    /// SW-10, D19: the test-support targets, each with the test targets that depend on it
    /// directly or through other test-support targets (sorted).
    ///
    /// A regular target is test-support when every target depending on it is a test target
    /// or another test-support target, and at least one test target reaches it that way. A
    /// target named by a product is never test-support: the product is a non-test dependent.
    /// ``testSupport(_:testNames:productTargets:)`` decides whether this inference applies.
    static func testSupportDependents(
        _ targets: [DeclaredTarget],
        testNames: Set<String>,
        productTargets: Set<String>
    ) -> [String: [String]] {
        var dependents: [String: Set<String>] = [:]
        for target in targets {
            for dependency in target.dependencies where dependency != target.name {
                dependents[dependency, default: []].insert(target.name)
            }
        }
        let candidates = supportCandidates(
            targets.filter { !productTargets.contains($0.name) },
            dependents: dependents,
            testNames: testNames
        )
        var result: [String: [String]] = [:]
        for name in candidates {
            let reached = testTargets(
                reaching: name,
                dependents: dependents,
                candidates: candidates,
                testNames: testNames
            )
            if !reached.isEmpty {
                result[name] = reached.sorted()
            }
        }
        return result
    }

    /// Regular targets whose dependents are all test targets or other such targets: start with
    /// every regular target that has a dependent, and drop those a non-test target outside
    /// the set depends on, until nothing changes.
    private static func supportCandidates(
        _ targets: [DeclaredTarget],
        dependents: [String: Set<String>],
        testNames: Set<String>
    ) -> Set<String> {
        var candidates = Set(
            targets
                .filter { $0.declaration == .target || $0.declaration == .systemLibrary }
                .map(\.name)
                .filter { dependents[$0] != nil }
        )
        var changed = true
        while changed {
            let disqualified = candidates.filter { name in
                (dependents[name] ?? []).contains { !testNames.contains($0) && !candidates.contains($0) }
            }
            candidates.subtract(disqualified)
            changed = !disqualified.isEmpty
        }
        return candidates
    }

    /// The test targets that depend on `name` directly or through other candidates.
    private static func testTargets(
        reaching name: String,
        dependents: [String: Set<String>],
        candidates: Set<String>,
        testNames: Set<String>
    ) -> Set<String> {
        var reached: Set<String> = []
        var visited: Set<String> = [name]
        var queue = [name]
        while let current = queue.popLast() {
            for dependent in dependents[current] ?? [] {
                if testNames.contains(dependent) {
                    reached.insert(dependent)
                } else if candidates.contains(dependent), visited.insert(dependent).inserted {
                    queue.append(dependent)
                }
            }
        }
        return reached
    }

    /// A package-relative path without `./`, empty components or a trailing slash, with `..`
    /// applied where it can be; `""` for the package root.
    static func normalisedPath(_ path: String) -> String {
        var components: [Substring] = []
        for component in path.split(separator: "/", omittingEmptySubsequences: true) where component != "." {
            if component == "..", let last = components.last, last != ".." {
                components.removeLast()
            } else {
                components.append(component)
            }
        }
        return components.joined(separator: "/")
    }
}
