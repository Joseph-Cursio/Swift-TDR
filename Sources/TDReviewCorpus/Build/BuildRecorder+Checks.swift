import Foundation

/// The refusals ``BuildRecorder`` makes before TD-Review runs: the pins a draw's batches share, the
/// binary's rule table, and §13.3's evaluation guards.
extension BuildRecorder {
    /// Refuses a batch whose toolchain line, TD-Review version, TD-Review binary or `revid.yml` differs from
    /// the ones `existing` recorded.
    func checkPins(_ existing: BuildDocument, toolchain: String, pins tdReview: TDReviewPins) throws {
        let name = existing.name
        if existing.toolchainLine != toolchain {
            throw CorpusError.refusal(
                "\(name) was built under \"\(existing.toolchainLine)\", not \"\(toolchain)\"; one draw is built "
                    + "under one toolchain"
            )
        }
        if existing.revidVersion != tdReview.version {
            throw CorpusError.refusal(
                "\(name) was built by TD-Review \(existing.revidVersion), not \(tdReview.version); one draw is built "
                    + "by one TD-Review"
            )
        }
        if existing.revidBinarySha256 != tdReview.binary {
            throw CorpusError.refusal(
                "\(name) was built by the TD-Review binary of SHA-256 \(existing.revidBinarySha256.prefix(12)), not "
                    + "\(tdReview.binary.prefix(12)); one draw is built by one TD-Review"
            )
        }
        if existing.revidConfigSha256 != tdReview.config {
            throw CorpusError.refusal(
                "\(name) was built under a revid.yml of SHA-256 \(existing.revidConfigSha256.prefix(12)), not "
                    + "\(tdReview.config.prefix(12)); one draw is built under one configuration"
            )
        }
    }

    /// Refuses a TD-Review binary whose `td-review rules` differs from this checkout's rule document: the
    /// recorded rule table is the checkout's, so it must be the binary's too.
    func checkRuleTable() throws {
        guard try tdReview.rules() == TDReviewRunner.expectedRules() else {
            throw CorpusError.refusal(
                "the --td-review binary's rule table differs from this checkout's; rebuild TD-Review from it "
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
