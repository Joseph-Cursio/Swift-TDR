import Foundation

/// The refusals ``BuildRecorder`` makes before revid runs: the pins a draw's batches share, the
/// binary's rule table, and §13.3's evaluation guards.
extension BuildRecorder {
    /// Refuses a batch whose toolchain line, revid version, revid binary or `revid.yml` differs from
    /// the ones `existing` recorded.
    func checkPins(_ existing: BuildDocument, toolchain: String, pins revid: TDReviewPins) throws {
        let name = existing.name
        if existing.toolchainLine != toolchain {
            throw CorpusError.refusal(
                "\(name) was built under \"\(existing.toolchainLine)\", not \"\(toolchain)\"; one draw is built "
                    + "under one toolchain"
            )
        }
        if existing.revidVersion != revid.version {
            throw CorpusError.refusal(
                "\(name) was built by revid \(existing.revidVersion), not \(revid.version); one draw is built by "
                    + "one revid"
            )
        }
        if existing.revidBinarySha256 != revid.binary {
            throw CorpusError.refusal(
                "\(name) was built by the revid binary of SHA-256 \(existing.revidBinarySha256.prefix(12)), not "
                    + "\(revid.binary.prefix(12)); one draw is built by one revid"
            )
        }
        if existing.revidConfigSha256 != revid.config {
            throw CorpusError.refusal(
                "\(name) was built under a revid.yml of SHA-256 \(existing.revidConfigSha256.prefix(12)), not "
                    + "\(revid.config.prefix(12)); one draw is built under one configuration"
            )
        }
    }

    /// Refuses a revid binary whose `revid rules` differs from this checkout's rule document: the
    /// recorded rule table is the checkout's, so it must be the binary's too.
    func checkRuleTable() throws {
        guard try revid.rules() == TDReviewRunner.expectedRules() else {
            throw CorpusError.refusal(
                "the --revid binary's rule table differs from this checkout's; rebuild revid from this checkout "
                    + "(swift build -c release) before corpus build"
            )
        }
    }

    /// §13.3: an evaluation draw is built only with `--open` and with its directory committed.
    func checkEvaluation(_ request: BuildRequest, opened: Bool) throws {
        let path = store.relativePath(store.drawDirectory(request.name))
        guard request.open else {
            throw CorpusError.refusal("\(request.name) is an evaluation draw: building it opens it, so pass --open "
                + "once its pull-request list and key sheet are committed")
        }
        let directory = store.drawDirectory(request.name).path
        let changed: [(status: String, path: String)]
        do {
            changed = try git.uncommittedChanges(in: directory)
        } catch {
            throw CorpusError.refusal("the commit state of \(path) does not read (\(error)); an evaluation draw is "
                + "built only from a committed draw directory")
        }
        let ignored = opened ? Self.buildFiles.union(["sheet.tsv"]) : Self.buildFiles
        let blocking = changed.filter { change in
            change.status.contains("D")
                || !ignored.contains(change.path.split(separator: "/").last.map(String.init) ?? change.path)
        }
        .map(\.path)
        .sorted()
        guard blocking.isEmpty else {
            let listed = blocking.joined(separator: ", ")
            throw CorpusError.refusal("\(path) has uncommitted or untracked changes (\(listed)); commit the draw "
                + "before building it")
        }
        guard git.isTracked("draw.json", in: directory) else {
            throw CorpusError.refusal("\(path)/draw.json is not committed; commit the draw before building it")
        }
    }

    /// §13.3 on an opened evaluation draw: its build record must be there and must not say `not-run`
    /// for a pull request the timing record shows was built, so a deleted or rolled-back `build.json`
    /// cannot make a built pull request build again.
    func checkBuildRecord(_ name: String) throws {
        guard let existing = try store.readBuild(name) else {
            throw CorpusError.refusal("\(name) is opened but build.json is missing; an evaluation draw never rebuilds "
                + "a built pull request (restore build.json from git)")
        }
        let statuses = Dictionary(existing.prs.map { ($0.id, $0.status) }) { first, _ in first }
        let timed = Set((try store.readBuildTiming(name)?.prs ?? []).map(\.id))
        let rolledBack = timed.filter { statuses[$0].map { $0 == .notRun } ?? true }.sorted()
        guard rolledBack.isEmpty else {
            throw CorpusError.refusal("\(name)'s build.json does not record as built what build-timing.json shows was "
                + "built (\(rolledBack.joined(separator: ", "))); an evaluation draw never rebuilds a built pull "
                + "request")
        }
    }
}
