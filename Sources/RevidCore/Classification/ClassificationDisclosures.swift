/// Header disclosure and warning lines for classification (RP-1, NFR-23, IN-6).
///
/// Each deferred piece of the first increment is disclosed rather than silently
/// approximated (see `docs/classification-decisions.md`). No line implies a bill of
/// health (FI-9).
public enum ClassificationDisclosures {
    /// SW-18: only identical bodies match across a key change.
    public static let renameMatching = "rename matching: identical bodies only (SW-18 not built)"
    /// CL-2, SW-14: support is scoped to the whole target.
    public static let supportScope =
        "support scope: target (over-approximated, CL-2); --support-scope callgraph not built (SW-14)"
    /// D11, SW-9: shown when a `Package.swift` manifest changed.
    public static let manifestChanged =
        "Package.swift changed: every test is Support-affected (declaration diff not built, SW-9)"
    /// D10, CL-4: shown when a resource or snapshot under a test target changed.
    public static let snapshotChanges =
        "snapshot changes read as Support-affected (Expectation-rerecorded not built, CL-4)"
    /// ID-4, D8: shown when any row is parameterised on either side.
    public static let parameterised =
        "parameterised tests: one row each; case deltas counted only when arguments are array literals (ID-4)"
    /// SW-15, D16: shown when any row carries `randomised-inputs`.
    public static let propertySilenceMarkers = "silence markers for property tests not built (SW-15, P1)"

    /// CL-6, SW-17, D15: shown when any row carries `config-dependent`.
    public static let configDependent =
        "#if conditions are not evaluated; config-dependent rows may not build at either revision "
            + "(CL-6, SW-17 not built)"
    /// SW-16b, D13, D16: shown when any row carries `randomised-inputs`, after the SW-15 line.
    public static let harnessLiterals =
        "property-test harness literals read as inputs; trial-budget directions not built (SW-16b, gated on VA-9)"
    /// D16: shown when a test body at either revision calls a SwiftPropertyLaws
    /// `check…PropertyLaws(` function, after the SW-16b line.
    public static let propertyLawsChecks =
        "SwiftPropertyLaws check…PropertyLaws calls are not recognised as randomised; "
            + "a change to one reads as an opaque assertion change (D16)"
    /// IN-1, D24: a warning when base and head resolve to the same commit.
    public static let sameCommit = "base and head are the same commit, so nothing was compared"
    /// IN-1, D24: added to ``sameCommit`` when the base was the default merge-base.
    public static let sameCommitHint = " (on the default branch? pass --base <rev>)"
    /// CL-8, ID-7, ID-8, CL-7: always shown; deferred pieces of the first increment.
    public static let notBuilt =
        "not built: classifier contradiction (CL-8, needs outcomes), manual matching (ID-7), "
            + "commit chaining (ID-8), production diff summary (CL-7)"
    /// `revid pr`'s version of ``notBuilt``: the findings engine applies CL-8 and builds CL-7's
    /// hunks, so only ID-7 and ID-8 are still deferred.
    public static let notBuiltForPR = "not built: manual matching (ID-7), commit chaining (ID-8)"

    /// The disclosure lines that apply, in their fixed order (NFR-1), followed by the
    /// snapshots' notes (NFR-23), deduplicated and sorted. SW-10 status is reported by the
    /// layout, not here (D19).
    static func lines(
        changedPaths: [ChangedPath],
        rows: [ClassifiedRow],
        anyParameterised: Bool,
        callsPropertyLaws: Bool,
        notes: [String]
    ) -> [String] {
        var lines = [renameMatching, supportScope]
        if changedPaths.contains(where: SupportAnalysis.isPackageManifest) {
            lines.append(manifestChanged)
        }
        if changedPaths.contains(where: { path in
            path.pathClass == .resourceOrSnapshot && (path.module != nil || !path.dependentTestModules.isEmpty)
        }) {
            lines.append(snapshotChanges)
        }
        if anyParameterised { lines.append(parameterised) }
        let anyRandomised = rows.contains { $0.flags.contains(.randomisedInputs) }
        if anyRandomised { lines.append(propertySilenceMarkers) }
        if rows.contains(where: { $0.flags.contains(.configDependent) }) {
            lines.append(configDependent)
        }
        if anyRandomised { lines.append(harnessLiterals) }
        if callsPropertyLaws { lines.append(propertyLawsChecks) }
        lines.append(notBuilt)
        return lines + Set(notes).sorted()
    }

    /// IN-6, D18: one line for every unclassified path together; ID-3: one line per key
    /// that still collides after tie-breaking, in either snapshot.
    static func warnings(changedPaths: [ChangedPath], base: [InventoryEntry], head: [InventoryEntry]) -> [String] {
        var warnings: [String] = []
        let unclassified = unclassifiedPaths(in: changedPaths)
        if !unclassified.isEmpty {
            warnings.append(unclassifiedWarning(unclassified))
        }
        let collisions = Set(
            IdentityResolver.unresolvedCollisions(in: base)
                + IdentityResolver.unresolvedCollisions(in: head)
        )
        for key in collisions.sorted(by: TestMatcher.keyPrecedes) {
            warnings.append("key collides after tie-breaking: \(key.description)")
        }
        return warnings
    }

    /// IN-6, D18: the changed paths classed `other`, sorted.
    public static func unclassifiedPaths(in changedPaths: [ChangedPath]) -> [String] {
        changedPaths.filter { $0.pathClass == .other }.map(\.path).sorted()
    }

    /// IN-6, D18, D24: `N changed path(s) not classified (IN-6): a, b, …`. With `shownPaths`, only
    /// that many paths are named and the rest are counted; the text report uses 3, while
    /// ``ClassificationResult/warnings`` (and so the JSON) keeps the full list.
    public static func unclassifiedWarning(_ paths: [String], shownPaths: Int? = nil) -> String {
        let prefix = "\(paths.count) changed path(s) not classified (IN-6): "
        guard let shownPaths, paths.count > shownPaths else {
            return prefix + paths.joined(separator: ", ")
        }
        let rest = paths.count - shownPaths
        return prefix + paths.prefix(shownPaths).joined(separator: ", ")
            + ", … (\(rest) more, listed as other under Changed paths)"
    }

    /// IN-1, D24: warnings about the revision selection itself: base and head being the same
    /// commit, with a hint to pass `--base` only when the base was the default merge-base.
    public static func selectionWarnings(_ selection: RevisionSelection) -> [String] {
        guard selection.base == selection.head else { return [] }
        return [sameCommit + (selection.baseSelection.hasPrefix("merge-base") ? sameCommitHint : "")]
    }

    /// D16: whether the entry's body calls a SwiftPropertyLaws `check…PropertyLaws(` function.
    /// Such a call is an opaque assertion-like call (D12), so its native form names it.
    static func callsPropertyLaws(_ entry: InventoryEntry) -> Bool {
        entry.body.assertions.contains { assertion in
            let name = assertion.kind
            return name.count > "checkPropertyLaws".count && name.hasPrefix("check") && name.hasSuffix("PropertyLaws")
        }
    }
}
