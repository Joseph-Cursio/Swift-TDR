/// The result of classifying every test between two revisions.
public struct ClassificationResult: Hashable, Sendable, Codable {
    /// Sorted by key. Exactly one row per distinct identity in base ∪ head (CL-1).
    public var rows: [ClassifiedRow]
    /// Every changed path with its class, sorted by path (IN-6).
    public var changedPaths: [ChangedPath]
    /// E137: the changed files outside the package, relative to the repository root, in the order a report names them.
    /// They have no class: the package's layout says nothing of them.
    public var outsidePaths: [String] = []
    /// Header disclosure lines about classification (RP-1, NFR-23), in a fixed order.
    public var disclosures: [String]
    /// Warnings, e.g. unclassified paths (IN-6) or unresolved key collisions.
    public var warnings: [String]

    public init(rows: [ClassifiedRow], changedPaths: [ChangedPath], disclosures: [String], warnings: [String]) {
        self.rows = rows
        self.changedPaths = changedPaths
        self.disclosures = disclosures
        self.warnings = warnings
    }

    /// Rows per class, in `ChangeClass.allCases` order, omitting zero counts.
    public var classCounts: [(ChangeClass, Int)] {
        ChangeClass.allCases.compactMap { changeClass in
            let count = rows.count { $0.changeClass == changeClass }
            return count == 0 ? nil : (changeClass, count)
        }
    }
}

/// Assigns each test exactly one change class, base → head (CL-1).
///
/// Language-neutral: the profile supplies the inventories, the changed paths with
/// their classes, and the body comparison (``BodyComparator``).
public struct ChangeClassifier: Sendable {
    public let comparator: any BodyComparator

    public init(comparator: any BodyComparator) {
        self.comparator = comparator
    }

    /// CL-1: one row per distinct identity after matching (ID-3, ID-5, ID-6, D1, D2, D6), each
    /// with exactly one class under the D3 precedence: Silenced > Modified-* >
    /// Support-affected > Unchanged. Unmatched base tests are Dropped, unmatched head
    /// tests New. Output is sorted throughout (NFR-1). `supportScope` is CL-2's: `callgraph`
    /// narrows support causes by the rows' context members (SW-14) and flags the rows it
    /// narrowed `narrowed`.
    public func classify(
        base: InventorySnapshot,
        head: InventorySnapshot,
        changedPaths: [ChangedPath],
        supportScope: SupportScope = .target
    ) -> ClassificationResult {
        let matching = TestMatcher(base: base, head: head)
        let support = SupportAnalysis(
            base: base, head: head, pairs: matching.pairs, changedPaths: changedPaths, scope: supportScope
        )
        let baseTexts = DeclaredTexts(base)
        let imports = ImportChanges(base: base, head: head)
        var rows = matching.pairs.map { pair in
            let changed = imports.causes(base: pair.base, head: pair.head)
            return row(for: pair, support: support, imports: changed, baseTexts: baseTexts)
        }
        rows += matching.noLongerDiscoverable.map { test in
            var row = Self.noLongerDiscoverableRow(test.entry, support: support)
            row.callersOfItsBody = test.function.map { function in
                PossibleReplacements.callers(of: function, framework: row.framework, in: matching.resolvedHead)
            } ?? []
            return row
        }
        rows += zip(matching.dropped, possibleReplacements(matching)).map { dropped, replacements in
            var row = Self.unmatchedRow(dropped, changeClass: .dropped)
            row.possibleReplacements = replacements
            return row
        }
        rows += matching.added.map { Self.unmatchedRow($0, changeClass: .new) }
        // Stable: rows that tie on key, file and class keep the matcher's total order (NFR-1).
        rows = rows.enumerated()
            .sorted { lhs, rhs in
                if Self.rowPrecedes(lhs.element, rhs.element) { return true }
                return !Self.rowPrecedes(rhs.element, lhs.element) && lhs.offset < rhs.offset
            }
            .map(\.element)

        let entries = base.entries + head.entries
        let disclosures = ClassificationDisclosures.lines(
            changedPaths: changedPaths,
            rows: rows,
            anyParameterised: entries.contains(where: \.isParameterized),
            callsPropertyLaws: entries.contains(where: ClassificationDisclosures.callsPropertyLaws),
            notes: base.notes + head.notes,
            supportScope: supportScope
        )
        return ClassificationResult(
            rows: rows,
            changedPaths: changedPaths.sorted(by: Self.pathPrecedes),
            disclosures: disclosures,
            warnings: ClassificationDisclosures.warnings(
                changedPaths: changedPaths,
                base: matching.resolvedBase,
                head: matching.resolvedHead
            )
        )
    }

    private func possibleReplacements(_ matching: TestMatcher) -> [[TestKey]] {
        PossibleReplacements.find(
            dropped: matching.dropped.map(\.entry), added: matching.added.map(\.entry), comparator: comparator
        )
    }

    /// E106, #42: the pair as the row compares it. A test that moved with its text unchanged may fold a helper on one
    /// side only, since each target agrees on its own helpers, or the same helper of another suite. Neither is an
    /// edit of its body, so both sides are read without their folds, and what the test reaches decides
    /// (``SupportReachChange``). When a helper of one name folds on both sides and differs, the folds stand.
    private static func comparable(_ pair: TestMatcher.Pair) -> TestMatcher.Pair {
        let (base, head) = (pair.base, pair.head)
        let (baseHelpers, headHelpers) = (base.fold?.helpers ?? [], head.fold?.helpers ?? [])
        let differs = baseHelpers.contains { old in
            headHelpers.contains { $0.baseName == old.baseName && $0.textHash != old.textHash }
        }
        guard base.bodyHash == head.bodyHash, baseHelpers.map(\.name) != headHelpers.map(\.name), !differs else {
            return pair
        }
        // A known issue in a helper the test did not reach before silences it (D4).
        let reachesSame = !SupportReachChange.differences(base: base, head: head).contains(where: \.isCertain)
        var unfolded = pair
        unfolded.base = base.unfolded(keepingMarkers: !reachesSame)
        unfolded.head = head.unfolded(keepingMarkers: !reachesSame)
        unfolded.isUnfolded = true
        return unfolded
    }

    /// A test present at both revisions (D3, D4, D7, D8, CL-3).
    private func row(
        for matched: TestMatcher.Pair, support: SupportAnalysis, imports: [SupportCause], baseTexts: DeclaredTexts
    ) -> ClassifiedRow {
        let pair = Self.comparable(matched)
        let (base, head) = (pair.base, pair.head)
        let rowSupport = support.causes(
            module: head.key.module,
            members: Set(base.contextMembers + head.contextMembers),
            own: imports + [SupportAnalysis.traitCause(base: base, head: head)].compactMap(\.self),
            reach: SupportReachChange.causes(base: base, head: head, isUnfolded: pair.isUnfolded)
        )
        var row = ClassifiedRow(
            key: head.key,
            baseKey: base.key,
            headKey: head.key,
            changeClass: .unchanged,
            framework: head.framework,
            file: head.file,
            match: pair.match,
            supportCauses: rowSupport.causes,
            caseDelta: StaticCaseDelta.between(base: base.arguments, head: head.arguments),
            flags: base.flags.union(head.flags).union(rowSupport.narrowed ? [.narrowed] : []),
            trialBudgets: head.body.trialBudgets,
            baseSpan: base.span,
            headSpan: head.span
        )
        // E125: a test that stayed reaches something else only because a support declaration was renamed or moved.
        row.isSupportReachedByMove = rowSupport.isReachOnly && (base.key != head.key || base.file != head.file)
        let silencing = Self.silencingMarkers(pair)
        let parameters = ParametersEdit(base: base, head: head, comparator: comparator)
        if !silencing.isEmpty {
            row.changeClass = .silenced
            row.silenceMarkers = silencing
            row.isSwitchedOff = head.isSwitchedOff && !pair.hasOtherLiveHead
        } else if base.bodyHash != head.bodyHash || base.foldedBodyHash != head.foldedBodyHash
            || base.arguments?.text != head.arguments?.text || parameters.reason != nil {
            // E106: a folded assertion helper's edit is an edit of its callers' bodies.
            let comparison = ArgumentsEdit.read(
                comparator.compare(base: base, head: parameters.head), base: base, head: parameters.head,
                supportMayDiffer: !rowSupport.causes.isEmpty || rowSupport.narrowed, spelled: comparator.spelled
            )
            apply(parameters.read(comparison), to: &row)
            row.reasons += Self.foldReasons(base: base, head: head)
            row.checksMovedInto = Self.places(of: comparison.movedInto, in: head)
        } else {
            row.changeClass = row.supportCauses.isEmpty ? .unchanged : .supportAffected
            return row
        }
        row.changedHelperFiles = Self.changedHelperFiles(base: base, head: head, baseTexts: baseTexts)
        return row
    }

    /// D4: the markers added at head, as a multiset; a removed one silences nothing. E147: nor does anything silence a
    /// test that was plainly switched off, unless the base has a live one of its name. One that is off now, where it
    /// had a condition, is silenced by the markers that do it, also by one that it already had.
    private static func silencingMarkers(_ pair: TestMatcher.Pair) -> [String] {
        let (base, head) = (pair.base, pair.head)
        let added = head.silenceMarkers.removingOccurrences(of: base.silenceMarkers).sorted()
        guard !base.isSwitchedOff else { return pair.hasOtherLiveBase ? added : [] }
        guard !base.mayBeSwitchedOff, !pair.hasOtherLiveHead else { return added }
        return (added + head.switchedOffBy.filter { !added.contains($0) }).sorted()
    }

    /// CL-3, D12, D13: the comparator's kind picks the modified class; an assertive
    /// result without a direction reads `unknown`. An input edit has one only when it just adds cases (E138).
    private func apply(_ comparison: BodyComparison, to row: inout ClassifiedRow) {
        switch comparison.kind {
        case .structural:
            row.changeClass = .modifiedStructural

        case .assertive:
            row.changeClass = .modifiedAssertive
            row.direction = comparison.direction ?? .unknown

        case .input:
            row.changeClass = .modifiedInput
            row.direction = comparison.direction == .stricter ? .stricter : nil
        }
        row.reasons = comparison.reasons
    }

    /// E139: `priceIs (PriceTests.swift)` for each of `functions` that the head test's target declares with an
    /// assertion; without the file when several declare one.
    private static func places(of functions: [String], in head: InventoryEntry) -> [String] {
        functions.sorted().compactMap { name in
            guard let files = head.fold?.assertingFunctions[name]?.files, let file = files.first else {
                return nil
            }
            return files.count == 1 ? "\(name) (\(file.split(separator: "/").last ?? ""))" : name
        }
    }

    /// E106: one reason per assertion helper both versions fold whose declaration changed, by
    /// spelled name (`Suite.name`), sorted.
    static func foldReasons(base: InventoryEntry, head: InventoryEntry) -> [String] {
        changedHelpers(base: base, head: head).map { foldReason(helper: $0.name) }.sorted()
    }

    /// E106, WL-1: the files other than the test's own that declare those helpers at head, or a function the head
    /// test calls that is new or edited: its text is nowhere in the base's test targets (#48). Sorted.
    static func changedHelperFiles(
        base: InventoryEntry, head: InventoryEntry, baseTexts: DeclaredTexts
    ) -> [String] {
        let new = head.reachedSupport.filter { item in
            item.kind == .helper && item.file != head.file && !baseTexts.contains(item.text)
        }
        let called = new.isEmpty ? [] : SupportReachChange.gained(new, base: base, head: head)
        return Set((changedHelpers(base: base, head: head).map(\.file)) + called.map(\.file))
            .subtracting([head.file]).sorted()
    }

    /// The assertion helpers both versions fold whose declaration changed, as head declares them.
    private static func changedHelpers(base: InventoryEntry, head: InventoryEntry) -> [FoldedHelper] {
        let baseHashes = Dictionary((base.fold?.helpers ?? []).map { ($0.name, $0.textHash) }) { first, _ in first }
        return (head.fold?.helpers ?? []).filter { helper in
            baseHashes[helper.name].map { $0 != helper.textHash } ?? false
        }
    }

    /// E106: the CL-3 reason for a changed folded helper.
    public static func foldReason(helper name: String) -> String {
        "assertion helper `\(name)` changed (E106)"
    }

    /// D6, CL-5: the test's function is still in head but the runner no longer finds it.
    private static func noLongerDiscoverableRow(_ base: InventoryEntry, support: SupportAnalysis) -> ClassifiedRow {
        let rowSupport = support.causes(module: base.key.module, members: Set(base.contextMembers))
        return ClassifiedRow(
            key: base.key,
            baseKey: base.key,
            headKey: nil,
            changeClass: .silenced,
            framework: base.framework,
            file: base.file,
            silenceMarkers: [noLongerDiscoverableMarker],
            supportCauses: rowSupport.causes,
            flags: base.flags.union(rowSupport.narrowed ? [.narrowed] : []),
            trialBudgets: base.body.trialBudgets,
            baseSpan: base.span
        )
    }

    /// ID-6, D2: a test nothing matched, with any `possible-split` links.
    private static func unmatchedRow(_ unmatched: TestMatcher.Unmatched, changeClass: ChangeClass) -> ClassifiedRow {
        let entry = unmatched.entry
        let isBase = changeClass == .dropped
        return ClassifiedRow(
            key: entry.key,
            baseKey: isBase ? entry.key : nil,
            headKey: isBase ? nil : entry.key,
            changeClass: changeClass,
            framework: entry.framework,
            file: entry.file,
            links: unmatched.links,
            flags: entry.flags,
            trialBudgets: entry.body.trialBudgets,
            baseSpan: isBase ? entry.span : nil,
            headSpan: isBase ? nil : entry.span
        )
    }

    /// Rows sort by key; file, class and line break ties between keys that still collide (ID-3).
    private static func rowPrecedes(_ lhs: ClassifiedRow, _ rhs: ClassifiedRow) -> Bool {
        if lhs.key != rhs.key { return TestMatcher.keyPrecedes(lhs.key, rhs.key) }
        if lhs.file != rhs.file { return lhs.file < rhs.file }
        if lhs.changeClass != rhs.changeClass { return lhs.changeClass.rawValue < rhs.changeClass.rawValue }
        return (lhs.headSpan ?? lhs.baseSpan)?.start ?? 0 < (rhs.headSpan ?? rhs.baseSpan)?.start ?? 0
    }

    /// IN-6: changed paths sort by path; change and class break ties.
    private static func pathPrecedes(_ lhs: ChangedPath, _ rhs: ChangedPath) -> Bool {
        if lhs.path != rhs.path { return lhs.path < rhs.path }
        if lhs.change != rhs.change { return lhs.change.rawValue < rhs.change.rawValue }
        return lhs.pathClass.rawValue < rhs.pathClass.rawValue
    }

    /// D6: the marker on a Silenced row whose function is no longer discoverable.
    private static let noLongerDiscoverableMarker = "no-longer-discoverable"
}
