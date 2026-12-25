import RevidCore

extension SwiftPackageLayout {
    /// D21: the name of the target that builds the Swift file at `path`; by convention, of its `<source dir>/<Name>/`
    /// or `Tests/<Name>/` directory. `nil` when no target does.
    func target(building path: String) -> String? {
        let classified = classify(path)
        guard [.test, .testSupport, .production].contains(classified.pathClass) else {
            return nil
        }
        if let module = classified.module {
            return module
        }
        let components = Self.normalisedComponents(of: path)
        guard let targets else {
            return components.count > 2 ? components[1] : nil
        }
        return Self.owner(of: components.joined(separator: "/"), among: targets)?.name
    }

    /// D6: whether no target can hold the Swift file at `path`: it is `other`, below no target's root, and, for a
    /// manifest that is not static, every target call was read (D25).
    func isOutsideEveryTarget(_ path: String) -> Bool {
        let joined = Self.normalisedComponents(of: path).joined(separator: "/")
        guard classify(path).pathClass == .other else {
            return false
        }
        return targets.map { Self.owner(of: joined, among: $0) == nil } ?? literalTargets.isUnclaimed(joined)
    }

    /// The target with the longest root that holds `path`.
    static func owner(of path: String, among targets: [Target]) -> Target? {
        targets
            .filter { isPath(path, under: $0.root) }
            .max { ($0.root.count, $1.name) < ($1.root.count, $0.name) }
    }
}
