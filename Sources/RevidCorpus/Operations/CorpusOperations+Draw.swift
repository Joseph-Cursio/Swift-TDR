import Foundation

/// `corpus draw` and `corpus draw --replay`.
public extension CorpusOperations {
    /// Draws: selects the repositories (pure), fetches their missing pull-request files through
    /// `host` (nil: offline, where a missing file is an error), selects the pull requests (pure), and
    /// writes the ledger entry, then `draw.json` and `sheet.tsv`. Refuses a name already used, a leftover
    /// directory of an interrupted draw, a frame that differs from the one the earlier draws used
    /// (the frame is frozen once a draw exists), and a ledger that changed while the pull-request files
    /// were fetched (another command wrote it; the selection read the old one).
    @discardableResult
    static func makeDraw(
        _ request: DrawRequest,
        host: (any CorpusHost)?,
        store: CorpusStore,
        identity: ToolIdentity
    ) throws -> DrawDocument {
        try DrawParameters.validateName(request.name)
        let ledgerBytes = store.exists(store.ledgerURL) ? try store.read(store.ledgerURL) : nil
        let ledger = try store.readLedger()
        try refuseTakenName(request.name, ledger: ledger, store: store)
        let frame = try store.readCorpusFrame()
        let digest = try frame.digest()
        if let earlier = ledger.draws.first(where: { $0.frameSha256 != digest }) {
            throw CorpusError.refusal(
                "the frame differs from the one draw \(earlier.name) used; the frame is frozen once a draw exists"
            )
        }
        let parameters = DrawParameters(
            name: request.name,
            split: request.split,
            repos: request.repos,
            perRepo: request.perRepo,
            seed: request.seed ?? DrawParameters.defaultSeed(frameSeed: frame.header.seed, name: request.name)
        )
        try parameters.validate()
        let files = try pullRequestFiles(
            frame: frame, parameters: parameters, fetching: host.map { ($0, request.today) }, store: store
        )
        let draw = try DrawSelector.draw(
            frame: frame,
            pullRequestFiles: files,
            earlierDraws: try ledger.draws.map { try store.readDraw($0.name) },
            parameters: parameters,
            identity: identity
        )
        let entry = LedgerEntry(
            name: parameters.name,
            split: parameters.split,
            seed: parameters.seed,
            repos: parameters.repos,
            perRepo: parameters.perRepo,
            asOf: frame.header.asOf,
            frameSha256: digest,
            revidCommit: identity.revidCommit,
            revidDirty: identity.revidDirty,
            ruleTable: identity.ruleTable,
            opened: false
        )
        try write(draw, ledger: ledger, readAs: ledgerBytes, appending: entry, store: store)
        return draw
    }

    /// Recomputes the draw `name` offline from the committed frame, pull-request files and earlier
    /// draws, with its ledger parameters and identity, and compares the bytes with its `draw.json`, and
    /// the current frame's digest with the one its ledger entry recorded. The digest is compared first:
    /// a changed frame that cannot be recomputed (it selects a repository with no committed file, or
    /// another window) is reported as a changed frame with the reason, not thrown as a missing input.
    static func replayDraw(_ name: String, store: CorpusStore) throws -> DrawReplay {
        let entry = try store.requireLedgerEntry(name)
        let ledger = try store.readLedger()
        let frame = try store.readCorpusFrame()
        let frameMatches = try frame.digest() == entry.frameSha256
        let recorded = try store.read(store.drawFile(name, "draw.json"))
        let parameters = DrawParameters(
            name: entry.name, split: entry.split, repos: entry.repos, perRepo: entry.perRepo, seed: entry.seed
        )
        let identity = ToolIdentity(
            revidCommit: entry.revidCommit, revidDirty: entry.revidDirty, ruleTable: entry.ruleTable
        )
        let recomputed: Data
        do {
            let files = try pullRequestFiles(frame: frame, parameters: parameters, fetching: nil, store: store)
            let draw = try DrawSelector.draw(
                frame: frame,
                pullRequestFiles: files,
                earlierDraws: try ledger.entries(before: name).map { try store.readDraw($0.name) },
                parameters: parameters,
                identity: identity
            )
            recomputed = try CorpusCoding.json(draw)
        } catch where !frameMatches {
            return DrawReplay(
                name: name, matches: false, recomputed: recorded, frameMatches: false,
                recomputeError: String(describing: error)
            )
        }
        return DrawReplay(
            name: name, matches: frameMatches && recomputed == recorded, recomputed: recomputed,
            frameMatches: frameMatches
        )
    }

    /// Refuses `name` when the ledger has it, or when its directory exists without a ledger entry (left
    /// by an interrupted draw).
    private static func refuseTakenName(_ name: String, ledger: Ledger, store: CorpusStore) throws {
        guard ledger.entry(named: name) == nil else {
            throw CorpusError.refusal("a draw named \(name) already exists")
        }
        guard !store.exists(store.drawDirectory(name)) else {
            let path = store.relativePath(store.drawDirectory(name))
            throw CorpusError.refusal(
                "\(path) exists without a ledger entry (an interrupted draw); remove it before drawing \(name)"
            )
        }
    }

    /// Writes the ledger with `entry` first, then the draw's files, so a draw directory never exists
    /// without its ledger entry; when writing the draw's files fails, the previous ledger is restored and
    /// the draw directory removed. `readBytes` is the ledger as the draw read it before fetching (nil:
    /// none): when the ledger now differs (a build opened a draw, or another draw was appended), nothing
    /// is written and the draw is refused, since the selection excluded the old ledger's draws.
    private static func write(
        _ draw: DrawDocument,
        ledger: Ledger,
        readAs readBytes: Data?,
        appending entry: LedgerEntry,
        store: CorpusStore
    ) throws {
        let previous = store.exists(store.ledgerURL) ? try store.read(store.ledgerURL) : nil
        guard previous == readBytes else {
            throw CorpusError.refusal(
                "\(store.relativePath(store.ledgerURL)) changed while drawing \(draw.name); draw again "
                    + "(the fetched pull-request files are kept)"
            )
        }
        try store.writeLedger(try ledger.appending(entry))
        do {
            try store.writeDraw(draw)
            try store.writeSheet(draw.name, rows: draw.prs.map { SheetRow(drawn: $0, split: draw.split) })
        } catch {
            try? FileManager.default.removeItem(at: store.drawDirectory(draw.name))
            if let previous {
                try? store.write(previous, to: store.ledgerURL)
            } else {
                try? FileManager.default.removeItem(at: store.ledgerURL)
            }
            throw error
        }
    }

    /// The pull-request files of the repositories stage one selects, by `databaseId`. `fetching` is the
    /// host missing files are fetched from and the current UTC day (nil: offline).
    private static func pullRequestFiles(
        frame: CorpusFrame,
        parameters: DrawParameters,
        fetching: (host: any CorpusHost, today: CorpusDay?)?,
        store: CorpusStore
    ) throws -> [Int: PullRequestFile] {
        var files: [Int: PullRequestFile] = [:]
        for repository in DrawSelector.selectRepositories(frame.repos, parameters: parameters).selected {
            files[repository.databaseId] = try pullRequestFile(
                repository.databaseId, frame: frame, fetching: fetching, store: store
            )
        }
        return files
    }

    /// The committed pull-request file of `databaseId`, fetched and written first when missing and a
    /// host is given. A file fetched for another window throws ``CorpusError/invalidInput(_:)``; a fetch
    /// before the window has closed is refused. A repository GitHub no longer resolves to the frame's
    /// `databaseId` is written as unavailable (0 pull requests, its reason), never skipped.
    private static func pullRequestFile(
        _ databaseId: Int,
        frame: CorpusFrame,
        fetching: (host: any CorpusHost, today: CorpusDay?)?,
        store: CorpusStore
    ) throws -> PullRequestFile {
        let header = frame.header
        if let file = try store.readPullRequests(databaseId: databaseId) {
            guard file.asOf == header.asOf, file.windowStart == header.windowStart,
                  file.windowEnd == header.windowEnd else {
                throw CorpusError.invalidInput(
                    "prs/\(databaseId).json was fetched for another window than the frame's"
                )
            }
            return file
        }
        guard let fetching else {
            throw CorpusError.missingInput("prs/\(databaseId).json has not been fetched (offline)")
        }
        try requireClosedWindow(ending: header.windowEnd, today: fetching.today)
        let eligible = frame.repos.first { $0.databaseId == databaseId && $0.status == .eligible }
        guard let repository = eligible else {
            throw CorpusError.invalidInput("repository \(databaseId) is not eligible in the frame")
        }
        let file: PullRequestFile
        do {
            file = try PullRequestEnumerator.fetch(
                repository: repository, window: header.window, asOf: header.asOf, host: fetching.host
            )
        } catch let unreachable as RepositoryUnreachable {
            file = try PullRequestEnumerator.unavailableFile(
                repository: repository, window: header.window, asOf: header.asOf, reason: unreachable.reason
            )
        }
        try store.writePullRequests(file)
        return file
    }
}
