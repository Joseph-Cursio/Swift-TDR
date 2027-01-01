import TDReviewCore

extension SwiftPackageLayout {
    /// D26: the header line when the fallback's one test target takes all of `Tests/`; none otherwise.
    static func wholeTestsDisclosures(_ targets: LiteralTargetRoots, manifestName: String) -> [String] {
        targets.wholeTestsOwner.map { name in
            [
                "except: \(name), the only test target in \(manifestName), has no directory of its own in Tests/, "
                    + "so every file there is its (D26)",
            ]
        } ?? []
    }

    /// D26: the header line in place of D25's when the lone test target may hold the files in `directories`.
    static func unclearTestsDisclosure(_ directories: [String], manifestName: String) -> String {
        "files under Tests/ whose target TD-Review cannot tell from \(manifestName) read other: "
            + "\(listed(directories)) (D26)"
    }

    /// D21: the name of the target that builds the Swift file at `path`; by convention, of its `<source dir>/<Name>/`
    /// or `Tests/<Name>/` directory (``conventionalSourceTarget(holding:)``). `nil` when no target does.
    func target(building path: String) -> String? {
        let classified = classify(path)
        guard [.test, .testSupport, .production].contains(classified.pathClass) else {
            return nil
        }
        if let module = classified.module {
            return module
        }
        guard let targets else {
            return conventionalSourceTarget(holding: path)?.name
        }
        return Self.owner(of: Self.normalisedComponents(of: path).joined(separator: "/"), among: targets)?.name
    }

    /// The convention layout's target for a file under a source or plugin directory: the one that takes the whole
    /// directory (D26), else `<Name>` at `<directory>/<Name>/`. `nil` for any other file.
    func conventionalSourceTarget(holding path: String) -> (name: String, root: String)? {
        let components = Self.normalisedComponents(of: path)
        guard components.count > 1,
              (LayoutBuilder.sourceDirectories + LayoutBuilder.pluginDirectories).contains(components[0]) else {
            return nil
        }
        if let whole = literalTargets.wholeSourceDirectories[components[0]] {
            return (whole, components[0])
        }
        return components.count > 2 ? (components[1], "\(components[0])/\(components[1])") : nil
    }

    /// Whether the directory at `path` can hold a test target's Swift file: in a target's root and not excluded there,
    /// or around one.
    func canHoldTests(_ path: String) -> Bool {
        guard testModule(forSwiftFile: "\(path)/A.swift") == nil else {
            return true
        }
        guard let targets else {
            return path == "Tests"
        }
        return targets.contains { $0.kind == .test && Self.isPath($0.root, under: path) }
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

    /// Whether the manifest gives `path` to its target as a resource; `false` when the manifest isn't static.
    func isResource(_ path: String) -> Bool {
        let resources = targets.flatMap { Self.owner(of: path, among: $0) }?.resources ?? []
        return resources.contains { path == $0 || Self.isPath(path, under: $0) }
    }
}
