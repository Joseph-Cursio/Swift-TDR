/// FI-5 (E50): what the exhaustiveness enumeration ranges over.
public enum EnumerationSpace {
    /// One outcome per distinction the rules can see (``CellView``): green, XPASS, red at an
    /// assertion, red elsewhere, a second red kind, D, the declared outcomes, harness and gated.
    public static let atoms: [Outcome] = [
        .pass, .xpass, .fail(site: .assertion), .fail(site: .setup), .error, .dncUnit, .skipped, .xfail,
        .harnessIncompatible(reason: "overlay"), .flaky(failures: 1, runs: 3),
    ]

    /// The capability profiles: full, lossy (XCTest), and no failure site.
    public static let profiles: [FrameworkCapabilities] = [
        FrameworkCapabilities(framework: "full", flags: flags(lossy: false, assertionSite: true)),
        FrameworkCapabilities(framework: "lossy", flags: flags(lossy: true, assertionSite: true)),
        FrameworkCapabilities(framework: "no-site", flags: flags(lossy: false, assertionSite: false)),
    ]

    /// A class with the facts its rules read: Modified classes with their directions.
    public struct ClassVariant: Hashable, Sendable {
        public var changeClass: ChangeClass
        public var direction: AssertionDirection?
        /// Enumerate every tuple; otherwise only the all-P tuple, where the edit kind decides (E50).
        public var full: Bool
    }

    /// Every class once, Modified assertive once per direction and input also as `stricter` (E138); only Unchanged,
    /// Support-affected, New, Dropped, Silenced and the `looser` edit enumerate every tuple (E50).
    public static let classes: [ClassVariant] = [
        ClassVariant(changeClass: .unchanged, direction: nil, full: true),
        ClassVariant(changeClass: .supportAffected, direction: nil, full: true),
        ClassVariant(changeClass: .new, direction: nil, full: true),
        ClassVariant(changeClass: .modifiedAssertive, direction: .looser, full: true),
        ClassVariant(changeClass: .modifiedAssertive, direction: .stricter, full: false),
        ClassVariant(changeClass: .modifiedAssertive, direction: .changed, full: false),
        ClassVariant(changeClass: .modifiedAssertive, direction: nil, full: false),
        ClassVariant(changeClass: .modifiedStructural, direction: nil, full: false),
        ClassVariant(changeClass: .modifiedInput, direction: nil, full: false),
        ClassVariant(changeClass: .modifiedInput, direction: .stricter, full: false),
        ClassVariant(changeClass: .expectationRerecorded, direction: nil, full: false),
        ClassVariant(changeClass: .dropped, direction: nil, full: true),
        ClassVariant(changeClass: .silenced, direction: nil, full: true),
    ]

    /// The cross-row facts a class's rules read: replacement, test-only, switched off, X3's diagnostic
    /// state and a removed target for Dropped and Silenced; a linked unclaimed hunk for New.
    public static func crossFacts(_ changeClass: ChangeClass) -> [CrossRowFacts] {
        let hunk = HunkID(path: "Sources/Lib/A.swift", start: 1, end: 2)
        switch changeClass {
        case .new:
            return [.empty, CrossRowFacts(escalations: [.linksUnclaimedHunk: "links \(hunk)"])]

        case .dropped, .silenced:
            var facts: [CrossRowFacts] = []
            for replacement in [nil, FindingLinks(replacement: [TestKey(module: "M", suitePath: [], name: "r()")])] {
                for raised in [[], [.testOnlyPR], [.switchedOff]] as [[EscalationCondition]]
                where changeClass == .silenced || raised != [.switchedOff] {
                    for diagnostics in [nil, [], [hunk]] as [[HunkID]?] {
                        var escalations: [EscalationCondition: String] = [:]
                        for condition in raised { escalations[condition] = condition.rawValue }
                        if diagnostics?.isEmpty == false { escalations[.diagnosticHunksUnlinked] = "unlinked" }
                        facts.append(CrossRowFacts(
                            replacement: replacement, escalations: escalations, diagnosticHunks: diagnostics
                        ))
                    }
                }
            }
            return facts + facts.map { fact in
                var removed = fact
                removed.targetIsRemoved = true
                return removed
            }

        default:
            return [.empty]
        }
    }

    static func flags(lossy: Bool, assertionSite: Bool) -> CapabilityFlags {
        CapabilityFlags(
            reportsSkipped: !lossy, reportsExpectedFailure: !lossy, reportsXPass: !lossy, caseIdentity: false,
            excludeGranularity: .file, assertionSite: assertionSite, stackFrames: false,
            inProcessParallelism: true, isolatedRun: true
        )
    }
}
