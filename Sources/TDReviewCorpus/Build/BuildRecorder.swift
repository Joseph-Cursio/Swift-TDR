import Foundation
import TDReviewCore

/// `corpus build`: runs `td-review pr --tier 0` on each screened pull request of a draw, serially, and
/// records its buildability (§16 M0). `build.json`, `build-timing.json` and `sheet.tsv` are written
/// after every pull request, so an interrupted build resumes with the pull requests not built yet.
/// Each entry records the landed pair TD-Review ran on; an entry whose pair the screen no longer names
/// (a re-screen moved it) is rebuilt on a tuning draw and kept, reported, on an evaluation draw.
///
/// Before the first pull request runs: the binary's `td-review rules` must equal this checkout's rule
/// document (so `rule_table` describes the binary, though `revid_commit` is the checkout's `HEAD`), an
/// existing sheet must read (``CorpusOperations/checkedSheetKeys(_:store:rows:)``), and every pull
/// request `--only` names must have its clone and landed pair.
///
/// An evaluation draw is a tool run under §13.3: it is built only with `--open`, only from a checkout
/// with no tracked change outside the corpus outputs (`revid_dirty` false), only when its directory
/// has no uncommitted or untracked changes (the build's own `build.json` and `build-timing.json`
/// aside, and `sheet.tsv` once opened, since the build rewrites it), and its opening is recorded in the
/// ledger before the first pull request. It never rebuilds a settled pull request: an opened draw whose
/// `build.json` is missing, or whose `build.json` says `not-run` for a pull request `build-timing.json`
/// records as built (a deleted or rolled-back record), is refused, and so is a deleted `build.json` or
/// `build-timing.json` git still tracks. Every batch of a draw must run under the toolchain line, TD-Review
/// version, TD-Review binary and `revid.yml` (both by SHA-256) the first one recorded.
public struct BuildRecorder {
    /// Files the build writes in the draw directory, never counted as uncommitted changes.
    static let buildFiles: Set<String> = ["build.json", "build-timing.json"]

    let store: CorpusStore
    let identity: ToolIdentity
    let tdReview: TDReviewRunner
    let clones: URL
    let machine: MachineReader
    let git: CorpusGit

    /// A recorder writing to `store`, building the clones under `clones` with `td-review`; `identity`
    /// must carry the toolchain line.
    public init(
        store: CorpusStore,
        identity: ToolIdentity,
        tdReview: TDReviewRunner,
        clones: URL,
        machine: MachineReader = MachineReader(),
        git: CorpusGit = CorpusGit()
    ) {
        self.store = store
        self.identity = identity
        self.tdReview = tdReview
        self.clones = clones
        self.machine = machine
        self.git = git
    }

    /// Builds the pull requests `request` selects and returns the draw's build record.
    @discardableResult
    public func build(_ request: BuildRequest) throws -> BuildDocument {
        let draw = try store.readDraw(request.name)
        let ledger = try store.readLedger()
        guard let ledgerEntry = ledger.entry(named: request.name) else {
            throw CorpusError.missingInput("the ledger has no draw named \(request.name)")
        }
        guard let screen = try store.readScreen(request.name) else {
            let path = store.relativePath(store.drawFile(request.name, "screen.json"))
            throw CorpusError.missingInput("\(path) does not exist (run corpus screen first)")
        }
        guard let toolchain = identity.toolchainLine else {
            throw CorpusError.invalidInput("the toolchain line was not read")
        }
        if draw.split == .evaluation {
            guard !identity.revidDirty else {
                throw CorpusError.refusal("\(request.name) is an evaluation draw: it is built only from a checkout "
                    + "with no tracked change outside the corpus outputs, so revid_commit reproduces it; commit first")
            }
            try checkEvaluation(request, opened: ledgerEntry.opened)
            if ledgerEntry.opened {
                try checkBuildRecord(draw.name)
            }
        }
        guard store.exists(store.tdReviewConfigURL) else {
            throw CorpusError.missingInput("\(store.relativePath(store.tdReviewConfigURL)) does not exist")
        }
        let config = ContentHash.sha256(try store.read(store.tdReviewConfigURL))
        let binary = try tdReview.binaryDigest()
        let version = try tdReview.version()
        try checkRuleTable()
        let document = try startingDocument(
            draw: draw, screen: screen, toolchain: toolchain,
            pins: TDReviewPins(version: version, binary: binary, config: config)
        )
        let selected = try selection(request, draw: draw, screen: screen, document: document)
        try CorpusOperations.checkedSheetKeys(
            request.name, store: store, rows: CorpusOperations.sheetRows(draw: draw, screen: screen)
        )
        try store.writeBuild(document)
        guard !selected.isEmpty else {
            try CorpusOperations.regenerateSheet(request.name, store: store)
            return document
        }
        if draw.split == .evaluation, !ledgerEntry.opened {
            // Re-read, not the ledger read at the start: a draw may have appended its entry while the
            // checks above ran (the rule table takes seconds), and writing the old ledger would drop it.
            try store.writeLedger(
                try store.readLedger().opening(request.name, revidCommit: identity.revidCommit, tdReviewBinary: binary)
            )
        }
        return try runBatch(selected, draw: draw, screen: screen, document: document)
    }

    /// Runs the `selected` pull requests in draw order as one batch, writing the record, the timing
    /// and the sheet after each.
    private func runBatch(
        _ selected: Set<String>, draw: DrawDocument, screen: ScreenDocument, document: BuildDocument
    ) throws -> BuildDocument {
        var document = document
        var timing = try store.readBuildTiming(draw.name)
            ?? BuildTimingDocument(name: draw.name, machine: machine.machine())
        let batch = timing.batches.count + 1
        timing.batches.append(BuildBatch(number: batch, loadBefore: machine.loadAverages()))
        let order = Dictionary(draw.prs.enumerated().map { ($0.element.id, $0.offset) }) { first, _ in first }
        let entries = Dictionary(screen.prs.map { ($0.id, $0) }) { first, _ in first }
        for drawn in draw.prs where selected.contains(drawn.id) {
            guard let screenEntry = entries[drawn.id] else {
                continue
            }
            let (entry, measured) = try run(drawn, screenEntry, batch: batch)
            // A missing clone never replaces a recorded result (an --only retry of an infra entry).
            if measured != nil || document.prs.first(where: { $0.id == entry.id })?.status ?? .notRun == .notRun {
                document.prs = document.prs.map { $0.id == entry.id ? entry : $0 }
            }
            if let measured {
                timing.prs = (timing.prs.filter { $0.id != measured.id } + [measured])
                    .sorted { (order[$0.id] ?? Int.max, $0.id) < (order[$1.id] ?? Int.max, $1.id) }
            }
            try store.writeBuild(document)
            try store.writeBuildTiming(timing)
            try CorpusOperations.regenerateSheet(draw.name, store: store)
        }
        timing.batches[timing.batches.count - 1].loadAfter = machine.loadAverages()
        try store.writeBuildTiming(timing)
        return document
    }

    /// One pull request through TD-Review, or a `not-run` entry when its clone is missing.
    private func run(_ drawn: DrawnPullRequest, _ screen: ScreenEntry, batch: Int) throws
        -> (BuildEntry, BuildTimingEntry?) {
        let clone = clones.appendingPathComponent(String(drawn.databaseId), isDirectory: true)
        guard let base = screen.landedBase, let head = screen.landedHead, store.exists(clone) else {
            return (BuildEntry(id: drawn.id, status: .notRun, detail: "no clone (run corpus fetch)"), nil)
        }
        let cutoff = drawn.mergedDay.description
        let result = try tdReview.pr(
            packagePath: clone.path, base: base, head: head, cutoff: cutoff, config: store.tdReviewConfigURL.path
        )
        var entry = BuildEntryReader.entry(id: drawn.id, cutoff: cutoff, result: result)
        entry.landedBase = base
        entry.landedHead = head
        let timing = (try? TDReviewReport.read(result.stdout))?.timing
        let measured = BuildTimingEntry(
            id: drawn.id, batch: batch, wallSeconds: result.wallSeconds,
            suspendedSeconds: result.suspendedSeconds, timing: timing
        )
        return (entry, measured)
    }

    /// The existing record, checked against this batch's toolchain, TD-Review (its version and its
    /// binary's SHA-256) and `revid.yml` (its SHA-256), with one entry per drawn pull request; or a new
    /// record of `not-run` entries. On a tuning draw an entry built on another landed pair than the
    /// screen's becomes `not-run`, so it is rebuilt; an evaluation draw keeps it (never rebuilt).
    private func startingDocument(
        draw: DrawDocument,
        screen: ScreenDocument,
        toolchain: String,
        pins: TDReviewPins
    ) throws -> BuildDocument {
        let existing = try store.readBuild(draw.name)
        if let existing {
            try checkPins(existing, toolchain: toolchain, pins: pins)
        }
        let built = Dictionary((existing?.prs ?? []).map { ($0.id, $0) }) { first, _ in first }
        let screened = Dictionary(screen.prs.map { ($0.id, $0) }) { first, _ in first }
        let entries = draw.prs.map { drawn in
            if let entry = built[drawn.id], entry.status != .notRun,
               draw.split == .evaluation || !entry.builtPairDiffers(from: screened[drawn.id]) {
                return entry
            }
            let status = screened[drawn.id]?.status
            let detail = status == .screened ? nil : "screen status \(status?.rawValue ?? "missing")"
            return BuildEntry(id: drawn.id, status: .notRun, detail: detail)
        }
        var document = existing
            ?? BuildDocument(
                name: draw.name, identity: identity, toolchainLine: toolchain, revidVersion: pins.version,
                revidBinarySha256: pins.binary, revidConfigSha256: pins.config, prs: []
            )
        document.prs = entries
        return document
    }

    /// The pull requests to build: those `--only` names, else every screened one still `not-run`.
    private func selection(
        _ request: BuildRequest, draw: DrawDocument, screen: ScreenDocument, document: BuildDocument
    ) throws -> Set<String> {
        let screened = Set(screen.prs.filter { $0.status == .screened }.map(\.id))
        let statuses = Dictionary(document.prs.map { ($0.id, $0.status) }) { first, _ in first }
        guard let only = request.only else {
            return Set(draw.prs.map(\.id).filter { screened.contains($0) && statuses[$0] == .notRun })
        }
        let unknown = only.filter { statuses[$0] == nil }.sorted()
        guard unknown.isEmpty else {
            throw CorpusError.invalidInput("--only names pull requests not in \(draw.name): "
                + unknown.joined(separator: ", "))
        }
        let unscreened = only.filter { !screened.contains($0) }.sorted()
        guard unscreened.isEmpty else {
            throw CorpusError.invalidInput("--only names pull requests that were not screened: "
                + unscreened.joined(separator: ", "))
        }
        let settled = only.filter { statuses[$0]?.isSettled == true }.sorted()
        guard draw.split != .evaluation || settled.isEmpty else {
            throw CorpusError.refusal("an evaluation draw never rebuilds a built pull request: "
                + settled.joined(separator: ", "))
        }
        let entries = Dictionary(screen.prs.map { ($0.id, $0) }) { first, _ in first }
        let drawn = Dictionary(draw.prs.map { ($0.id, $0) }) { first, _ in first }
        let unbuildable = only.filter { id in
            guard let pullRequest = drawn[id], let entry = entries[id], entry.landedBase != nil,
                  entry.landedHead != nil else {
                return true
            }
            return !store.exists(clones.appendingPathComponent(String(pullRequest.databaseId), isDirectory: true))
        }
        .sorted()
        guard unbuildable.isEmpty else {
            throw CorpusError.missingInput("--only names pull requests with no clone or landed pair under "
                + "\(clones.path) (run corpus fetch and corpus screen): " + unbuildable.joined(separator: ", "))
        }
        return Set(only)
    }
}
