import TDReviewCore

/// C4 (static arm) and WL-1's module filter (E45, E47): the production targets each test target
/// reaches through its transitive dependencies, read from the static manifest (D19).
enum SwiftModuleReach {
    /// The target kinds whose files are production (IN-6, D19).
    private static let productionKinds: Set<SwiftPackageTarget.Kind> = [.regular, .executable, .macro, .plugin]

    /// Each test target → the production targets in its dependency closure (through test-support
    /// and other targets; `.product` dependencies are external and not followed). `nil` under the
    /// convention fallback or with no manifest, where the targets' dependencies are not known.
    static func reach(of side: SwiftPackageSide) -> ModuleReach? {
        guard let targets = side.layout.targets, let manifest = side.manifest,
              let declared = ManifestReader.read(manifest) else {
            return nil
        }
        var dependencies: [String: [String]] = [:]
        for target in declared.targets where dependencies[target.name] == nil {
            dependencies[target.name] = target.dependencies
        }
        let production = Set(targets.filter { productionKinds.contains($0.kind) }.map(\.name))
        var reach: [String: [String]] = [:]
        for test in targets where test.kind == .test {
            var visited: Set<String> = [test.name]
            var pending = [test.name]
            while let name = pending.popLast() {
                for dependency in dependencies[name] ?? [] where visited.insert(dependency).inserted {
                    pending.append(dependency)
                }
            }
            reach[test.name] = visited.filter(production.contains).sorted()
        }
        return ModuleReach(reach: reach)
    }
}
