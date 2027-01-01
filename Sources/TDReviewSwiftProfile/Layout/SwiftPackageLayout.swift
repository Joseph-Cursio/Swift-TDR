import TDReviewCore

/// Which target each path of a SwiftPM package belongs to (IN-6, SW-10, D19).
///
/// Built from a syntactic read of `Package.swift` (never executed, NFR-8), or by SwiftPM
/// convention when the manifest is missing or not static. Paths are relative to the
/// package root.
public struct SwiftPackageLayout: Hashable, Sendable {
    /// One target as the layout knows it.
    public typealias Target = SwiftPackageTarget

    /// D19: the header line when the targets come from `Package.swift`.
    public static let staticManifestDisclosure = "targets read from Package.swift without running it (D19)"
    /// D19: the header line when `Package.swift` is not static and the convention is used.
    public static let conventionFallbackDisclosure = """
        targets mapped by SwiftPM convention; Package.swift is not static, so custom path:/exclude: \
        and test-support targets (SW-10) are not honoured (D19)
        """
    /// D19: the header line when the revision has no manifest.
    public static let noManifestDisclosure = "targets mapped by SwiftPM convention; no Package.swift (D19)"
    /// D19, SW-10: no product names a target and no executable target uses one, so the code
    /// under test cannot be told from test helpers.
    public static let testSupportNotInferredDisclosure = """
        no product or executable target identifies the code under test, so test-support targets \
        (SW-10) are not inferred (D19)
        """
    /// D19, SW-10: `products:` is not static (or the manifest touches `.products`).
    public static let productsNotStaticDisclosure = """
        products: is not static, so test-support targets (SW-10) are not inferred (D19)
        """

    /// D19: the header line when the targets come from the manifest file `name`.
    public static func staticManifestDisclosure(for name: String) -> String {
        "targets read from \(name) without running it (D19)"
    }

    /// D19: the header line when the manifest file `name` is not static and the convention is used.
    public static func conventionFallbackDisclosure(for name: String) -> String {
        "targets mapped by SwiftPM convention; \(name) is not static, so custom path:/exclude: "
            + "and test-support targets (SW-10) are not honoured (D19)"
    }

    /// D25: the header line naming the fallback's test targets whose literal `path:` it keeps.
    public static func literalTestRootsDisclosure(_ names: [String], manifestName: String) -> String {
        "except: test targets whose path: is a string literal in \(manifestName) keep it: \(listed(names)) (D25)"
    }

    /// D25: the header line naming the directories under `Tests/` whose files no target can hold.
    public static func unclaimedTestsDisclosure(_ directories: [String], manifestName: String) -> String {
        "files under Tests/ that no target in \(manifestName) can hold read other: \(listed(directories)) (D25)"
    }

    /// D25: the header line naming the Swift files a literal `exclude:` or `resources:` takes out of a test target.
    public static func literalExclusionsDisclosure(_ files: [String], manifestName: String) -> String {
        "except: Swift files that a literal exclude: or resources: in \(manifestName) takes out of their test target "
            + "are not inventoried: \(listed(files)) (D25)"
    }

    /// SwiftPM convention: `Tests/<Target>/` is a test target; a file under `Sources/`, `Source/`,
    /// `src/`, `srcs/` or `Plugins/` is production when SwiftPM builds or processes it by its path
    /// alone (``SwiftPMFileRules``, E99), else `other`.
    public static let conventional = Self(targets: nil, disclosures: [])

    /// Provider configuration files (IN-6, CF-1). Matched by file name at any depth,
    /// because SwiftLint and both formatters also read nested copies.
    private static let nestedProviderConfigNames: Set<String> = [
        ".swiftlint.yml", ".swift-format", ".swiftformat",
    ]

    /// Provider configuration files read only at the package root.
    private static let rootProviderConfigNames: Set<String> = [
        ".swiftprojectlint.yml", ConfigLoader.fileName, ConfigLoader.formerFileName,
    ]

    /// Finding 19: SwiftPM's predefined source directories, plus `Plugins`.
    private static let conventionalProductionRoots = Set(LayoutBuilder.sourceDirectories + ["Plugins"])

    /// `nil` for the convention layout.
    public var targets: [Target]?
    /// Header lines describing how the layout was obtained (D19), in a fixed order.
    public var disclosures: [String]
    /// CF-1 (E59): the test-support targets and snapshot globs `.td-review.yml` declares.
    public var declarations: ClassificationDeclarations
    /// The convention layout's test targets (`Tests/<Name>/` holding Swift files, D25's read test
    /// targets holding one), sorted: what a declared snapshot or declared support target marks when no
    /// manifest says more.
    public var conventionTestModules: [String]
    /// D25: under the fallback, the target calls a non-static manifest spells with literals.
    var literalTargets: LiteralTargetRoots = .unread
    /// D25: the Swift files that ``literalExclusionsDisclosure(_:manifestName:)`` lists, sorted.
    private(set) var literalExclusions: [String] = []

    public init(
        targets: [Target]?,
        disclosures: [String],
        declarations: ClassificationDeclarations = .empty,
        conventionTestModules: [String] = []
    ) {
        self.targets = targets
        self.disclosures = disclosures
        self.declarations = declarations
        self.conventionTestModules = conventionTestModules
    }

    /// Every test target's name, sorted.
    public var testModules: [String] {
        targets.map { $0.filter { $0.kind == .test }.map(\.name).sorted() } ?? conventionTestModules
    }

    /// The layout described by a manifest's source text; `.conventional` (with a disclosure)
    /// when it is `nil` or not static (D19), refined for a manifest that is not static by the target
    /// calls it spells with literals (D25).
    ///
    /// `paths` are the revision's package-relative file paths. A target without `path:` is
    /// rooted in the first of SwiftPM's predefined directories that exists among them
    /// (`Sources`, `Source`, `src`, `srcs`; `Tests` first for test targets; `Plugins` for
    /// plugins), else the first of the list: in the folder with its name, or in the whole directory when it is the
    /// only target of its group and has no such folder (D26). `manifestName` is the file the text came from
    /// (``ManifestSelection``), named in the disclosure.
    ///
    /// `unlisted` are the entries of the tree that are in no path (D26): submodules and links that are not followed.
    ///
    /// `declarations` (CF-1, E59) adds `.td-review.yml`'s test-support targets and snapshot globs.
    public static func parse(
        manifest: String?,
        paths: [String] = [],
        unlisted: [String] = [],
        manifestName: String = "Package.swift",
        declarations: ClassificationDeclarations = .empty
    ) -> Self {
        let convention = conventionModules(paths)
        let supportLines = conventionSupportDisclosures(declarations)
        guard let manifest else {
            return Self(
                targets: nil, disclosures: [noManifestDisclosure] + supportLines,
                declarations: declarations, conventionTestModules: convention
            )
        }
        guard let declared = ManifestReader.read(manifest) else {
            let literal = LiteralTargetRoots.read(manifest, paths: paths, unlisted: unlisted)
            return fallback(literal, paths: paths, manifestName: manifestName, declarations: declarations)
        }
        let mapped = LayoutBuilder.targets(
            from: declared, paths: paths, unlisted: unlisted, declaredSupport: declarations.testSupport
        )
        let lines = [staticManifestDisclosure(for: manifestName)] + mapped.disclosures
        return Self(targets: mapped.targets, disclosures: lines, declarations: declarations)
    }

    /// D19, D25: the convention layout for a manifest that is not static, refined by the target calls
    /// it spells with literals (``LiteralTargetRoots``), with a header line for each refinement that
    /// changes where a file goes.
    private static func fallback(
        _ literal: LiteralTargetRoots, paths: [String], manifestName: String, declarations: ClassificationDeclarations
    ) -> Self {
        var layout = Self(targets: nil, disclosures: [], declarations: declarations)
        layout.literalTargets = literal
        var modules: Set<String> = []
        var moved: Set<String> = []
        var unclaimed: Set<String> = []
        var leftOut: Set<String> = []
        for path in paths {
            let components = normalisedComponents(of: path)
            let joined = components.joined(separator: "/")
            let classified = layout.classify(path)
            if classified.pathClass == .test, let module = classified.module {
                modules.insert(module)
            }
            if joined.hasSuffix(".swift"), classified.pathClass == .resourceOrSnapshot, classified.module != nil {
                leftOut.insert(joined)
            }
            guard components.count > 2, components[0] == "Tests" else { continue }
            if let owner = layout.literalTargets.testTarget(holding: joined), layout.literalTargets.isMoved(owner) {
                moved.insert(owner.name)
            } else if classified.pathClass == .other {
                unclaimed.insert("Tests/\(components[1])")
            }
        }
        layout.conventionTestModules = modules.sorted()
        var lines = [conventionFallbackDisclosure(for: manifestName)]
        if !moved.isEmpty {
            lines.append(literalTestRootsDisclosure(moved.sorted(), manifestName: manifestName))
        }
        lines += wholeTestsDisclosures(layout.literalTargets, manifestName: manifestName)
        if !unclaimed.isEmpty {
            let line = layout.literalTargets.isTestsOwnerUnclear ? unclearTestsDisclosure : unclaimedTestsDisclosure
            lines.append(line(unclaimed.sorted(), manifestName))
        }
        layout.literalExclusions = leftOut.sorted()
        if !leftOut.isEmpty {
            lines.append(literalExclusionsDisclosure(layout.literalExclusions, manifestName: manifestName))
        }
        layout.disclosures = lines + conventionSupportDisclosures(declarations)
        return layout
    }

    /// The first three of `names`, then how many more.
    static func listed(_ names: [String]) -> String {
        let shown = names.prefix(3).joined(separator: ", ")
        return names.count > 3 ? "\(shown) and \(names.count - 3) more" : shown
    }

    /// The convention layout's test targets: `Tests/<Name>/` directories holding a Swift file.
    static func conventionModules(_ paths: [String]) -> [String] {
        let names = paths.compactMap { path -> String? in
            let parts = normalisedComponents(of: path)
            return parts.count > 2 && parts[0] == "Tests" && path.hasSuffix(".swift") ? parts[1] : nil
        }
        return Set(names).sorted()
    }

    /// CF-1 under the convention layout: a declared support target is `<source dir>/<Name>/`, and
    /// marks every test target, since no manifest says which depend on it.
    static func conventionSupportDisclosures(_ declarations: ClassificationDeclarations) -> [String] {
        guard !declarations.testSupport.isEmpty else {
            return []
        }
        let names = Set(declarations.testSupport).sorted().joined(separator: ", ")
        let scope = "by convention, so each marks every test target"
        return ["test support declared in .td-review.yml (CF-1): \(names); \(scope)"]
    }

    /// The test target module for a Swift file, or `nil` when the file is not in a test
    /// target (or is excluded). Used by the inventory.
    public func testModule(forSwiftFile path: String) -> String? {
        let classified = classify(path)
        return classified.pathClass == .test ? classified.module : nil
    }

    /// D6: the test target a Swift file belongs to by its place though the target doesn't build it: excluded or a
    /// resource there (D19). `nil` for any other file, one whose target is gone included.
    func unbuiltTestModule(forSwiftFile path: String) -> String? {
        guard path.hasSuffix(".swift") else {
            return nil
        }
        let classified = classify(path)
        return classified.pathClass == .resourceOrSnapshot ? classified.module : nil
    }

    /// IN-6: the class of one package-relative path, its target module (for `test`,
    /// `test-support` and `resource/snapshot` paths) and, for `test-support`, the test
    /// targets that depend on its target (SW-10, D19).
    ///
    /// First match wins:
    /// - `Package.swift`, `Package@swift-*.swift`, `Package.resolved` at the root: `manifest`.
    /// - `.swiftlint.yml`, `.swift-format`, `.swiftformat` (any depth), `.swiftprojectlint.yml`,
    ///   `.td-review.yml` and its former name (root), and anything under `.swiftlint/`: `provider config`.
    /// - Convention layout: a file under `Sources/**`, `Source/**`, `src/**`, `srcs/**`,
    ///   `Plugins/**` that SwiftPM builds or processes by its path alone (``SwiftPMFileRules``,
    ///   E99) is `production`, any other file there `other`; `Tests/<Target>/**.swift` is `test`
    ///   and any other file under `Tests/<Target>/` is `resource/snapshot` (D10), module `<Target>`.
    ///   D25: under a non-static manifest, a file under the root of a `.testTarget` call it spells
    ///   with literals (at `Tests` or below, the longest) takes that module instead, and when every
    ///   target call was read, a file under `Tests/` that no read root holds is `other`, and one that a
    ///   literal `exclude:` or `resources:` of its test target names, and no other read root holds, is
    ///   `resource/snapshot` of it. D26: a lone test target there may take all of `Tests/`.
    /// - Manifest layout (the target with the longest root containing the path): under a test
    ///   target, an excluded path or one under a `resources:` rule is `resource/snapshot` of
    ///   that target (never inventoried), any other `.swift` file is `test` and anything else
    ///   `resource/snapshot`; an excluded path of any other target is `other`; under a
    ///   test-support target, `test-support`; under any other target, `production`.
    /// - Everything else: `other`.
    public func classify(_ path: String) -> SwiftPathClassification {
        let components = Self.normalisedComponents(of: path)
        guard let first = components.first, let last = components.last else {
            return SwiftPathClassification(pathClass: .other)
        }
        if components.count == 1, Self.isManifest(first) {
            return SwiftPathClassification(pathClass: .manifest)
        }
        if Self.nestedProviderConfigNames.contains(last)
            || (components.count == 1 && Self.rootProviderConfigNames.contains(first))
            || (components.count > 1 && first == ".swiftlint") {
            return SwiftPathClassification(pathClass: .providerConfig)
        }
        let joined = components.joined(separator: "/")
        let classified = targets.map { Self.manifestClass(joined, targets: $0) } ?? conventionalClass(components)
        // CF-1 (E59): a declared snapshot outside every test and test-support target.
        if [.production, .other].contains(classified.pathClass), declarations.isSnapshot(joined) {
            return SwiftPathClassification(pathClass: .resourceOrSnapshot, dependentTestModules: testModules)
        }
        return classified
    }

    // MARK: - Rules

    private func conventionalClass(_ components: [String]) -> SwiftPathClassification {
        guard let first = components.first, let last = components.last else {
            return SwiftPathClassification(pathClass: .other)
        }
        if components.count > 2, LayoutBuilder.sourceDirectories.contains(first),
           declarations.testSupport.contains(components[1]) {
            return SwiftPathClassification(
                pathClass: .testSupport, module: components[1], dependentTestModules: conventionTestModules
            )
        }
        // E99: a fallback reads no exclude:, resources: or plugins: of these targets (D25 reads test targets'), so a
        // file SwiftPM would not build by its path alone belongs to no target.
        if components.count > 1, Self.conventionalProductionRoots.contains(first) {
            // D26: where one target takes the whole directory, the directory is its root, as `<Target>` is elsewhere.
            let below = (literalTargets.wholeSourceDirectories[first].map { [$0] } ?? []) + components.dropFirst()
            return SwiftPathClassification(pathClass: SwiftPMFileRules.isBuilt(below[...]) ? .production : .other)
        }
        let pathClass: PathClass = last.hasSuffix(".swift") ? .test : .resourceOrSnapshot
        // D25: a read test target's root holds its files; a path no read root can hold is no target's.
        if components.count > 1, first == "Tests" {
            let joined = components.joined(separator: "/")
            if let owner = literalTargets.testTarget(holding: joined) {
                let isLeftOut = literalTargets.isLeftOut(joined, of: owner)
                return SwiftPathClassification(
                    pathClass: isLeftOut ? .resourceOrSnapshot : pathClass, module: owner.name
                )
            }
            if literalTargets.isUnclaimed(joined) {
                return SwiftPathClassification(pathClass: .other)
            }
        }
        if components.count > 2, first == "Tests" {
            return SwiftPathClassification(pathClass: pathClass, module: components[1])
        }
        return SwiftPathClassification(pathClass: .other)
    }

    private static func manifestClass(_ path: String, targets: [Target]) -> SwiftPathClassification {
        guard let owner = owner(of: path, among: targets) else {
            return SwiftPathClassification(pathClass: .other)
        }
        func covers(_ entries: [String]) -> Bool {
            entries.contains { path == $0 || isPath(path, under: $0) }
        }
        // D19: excluded and resource paths of a test target are its resources or snapshots;
        // an excluded path of any other target belongs to no target.
        let isExcluded = covers(owner.excluded)
        guard owner.kind == .test || !isExcluded else {
            return SwiftPathClassification(pathClass: .other)
        }
        switch owner.kind {
        case .test:
            let isSource = path.hasSuffix(".swift") && !isExcluded && !covers(owner.resources)
            return SwiftPathClassification(pathClass: isSource ? .test : .resourceOrSnapshot, module: owner.name)

        case .testSupport:
            return SwiftPathClassification(
                pathClass: .testSupport,
                module: owner.name,
                dependentTestModules: owner.dependentTestModules
            )

        case .regular, .executable, .macro, .plugin:
            return SwiftPathClassification(pathClass: .production)
        }
    }

    /// Whether `path` lies inside the directory `root` (`""` is the package root).
    static func isPath(_ path: String, under root: String) -> Bool {
        root.isEmpty || path.hasPrefix(root + "/")
    }

    /// `Package.swift`, a version-specific `Package@swift-<version>.swift`, or `Package.resolved`.
    private static func isManifest(_ name: String) -> Bool {
        name == "Package.swift"
            || name == "Package.resolved"
            || (name.hasPrefix("Package@swift-") && name.hasSuffix(".swift"))
    }

    /// Path components with any leading `./` and empty components removed.
    static func normalisedComponents(of path: String) -> [String] {
        Array(
            path.split(separator: "/", omittingEmptySubsequences: true)
                .map(String.init)
                .drop { $0 == "." }
        )
    }
}
