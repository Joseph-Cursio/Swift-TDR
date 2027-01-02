/// Everything the findings engine reads beside the rows (E37–E47).
public struct FindingsContext: Sendable {
    public var tier: Tier
    public var arms: [ArmResult]
    /// Sorted by framework. A framework missing here is treated as fully lossy (E40).
    public var capabilities: [FrameworkCapabilities]
    /// EX-13: why the base is broken, or `nil`.
    public var baseBroken: String?
    public var linkage: LinkageReport
    /// IN-6's changed paths: test-only and production-only (E47).
    public var changedPaths: [ChangedPath]
    /// E137: the changed files outside the package, which the package's tests may run all the same.
    public var outsidePaths: [String]
    /// C4: more than this many flips outside the touched modules fire it (illustrative, CF-1 later).
    public var blastRadiusThreshold: Int
    /// CF-2: the configured known-flaky tests, as the report prints their keys.
    public var knownFlaky: [String]
    /// SW-9, E100: the test targets the head has, sorted: one that it keeps with every test removed is no deleted
    /// target. `nil` when the profile doesn't say, and then none counts as deleted (E155).
    public var headTestModules: [String]?

    public init(tier: Tier, arms: [ArmResult], capabilities: [FrameworkCapabilities], baseBroken: String?) {
        self.tier = tier
        self.arms = arms.sorted { $0.arm < $1.arm }
        self.capabilities = capabilities.sorted()
        self.baseBroken = baseBroken
        linkage = .notBuilt("not run")
        changedPaths = []
        outsidePaths = []
        blastRadiusThreshold = 2
        knownFlaky = []
        headTestModules = nil
    }

    /// The flags of `framework`'s channel.
    public func flags(for framework: String) -> CapabilityFlags {
        capabilities.first { $0.framework == framework }?.flags ?? FrameworkCapabilities.lossy
    }

    /// Whether `framework` is listed.
    public func knows(_ framework: String) -> Bool {
        capabilities.contains { $0.framework == framework }
    }

    /// The cell context of a row read through `framework`'s channel.
    public func cellContext(for framework: String) -> CellContext {
        var details: [Arm: String] = [:]
        for arm in arms where arm.status == .notRun {
            details[arm.arm] = arm.statusDetail ?? "not run"
        }
        return CellContext(tier: tier, assertionSite: flags(for: framework).assertionSite, notRunDetails: details)
    }

    /// E155: whether the pull request removed the test target of `row`, a dropped or silenced test.
    public func targetIsRemoved(_ row: MatrixRow) -> Bool {
        guard let headTestModules, [.dropped, .silenced].contains(row.changeClass) else {
            return false
        }
        return !headTestModules.contains((row.baseKey ?? row.key).module)
    }

    /// E100: R11's own build failed, read from the arms.
    public var headBroken: HeadBuildFailure? {
        HeadBuildFailure(arms)
    }

    /// E47: the PR's production diff, from its changed paths and the files whose code stays the same (E129).
    public var productionDiff: ProductionDiff {
        ProductionDiff(changedPaths, sameCode: Set(linkage.sameCodeFiles))
    }

    /// The requirements a row read through `framework` meets (NO-4, §11.2).
    public func satisfied(for row: MatrixRow) -> Set<Requirement> {
        let flags = flags(for: row.framework)
        var met: Set<Requirement> = []
        if flags.reportsSkipped { met.insert(.reportsSkipped) }
        if flags.reportsExpectedFailure { met.insert(.reportsExpectedFailure) }
        if flags.reportsXPass { met.insert(.reportsXPass) }
        if flags.assertionSite { met.insert(.assertionSite) }
        if !row.facts.isRandomised { met.insert(.notRandomised) }
        if linkage.state.isBuilt { met.insert(.linkage) }
        if linkage.moduleReach != nil { met.insert(.moduleReach) }
        return met
    }
}
