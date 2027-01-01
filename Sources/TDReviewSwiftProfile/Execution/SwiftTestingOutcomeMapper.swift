import TDReviewCore

/// SW-1, SW-1a, SW-1b, NO-1–NO-3: one test's observations → its outcome and evidence.
///
/// Precedence, highest first (E3, amended by E43): a failure in setup (`FAIL(setup)`); a failure
/// at an assertion (`FAIL@A`); a thrown error (`ERROR`); any other failure (`FAIL(outside)`);
/// cancellation; a known issue that did not happen (`XPASS`); a known issue (`XFAIL`); a skip;
/// `PASS` when the test ended. Warnings never change the outcome.
struct SwiftTestingOutcomeMapper {
    /// NO-2: the detail line of a red issue located at the test's declaration.
    static let declarationDetail = "location: the test's declaration; the runner gave none (NO-2)"

    var locator: FailureSiteLocator?
    var paths: PackagePaths
    /// E119: the runner's module names, back to their targets'.
    var modules = TestModuleNames()

    /// E5: in a process that died, a test with no `testEnded` or `testSkipped` is left for an
    /// isolated rerun; in one that finished, it reads INFRA.
    func result(for observation: TestObservation, processCompleted: Bool) -> TestRunResult? {
        guard let key = RunnerTestID.key(from: observation.runnerID).map(modules.key) else {
            return nil
        }
        let declared = observation.declaredLocation
        // E90: a `#fileID` spelling (a file path outside the package root) names a test file.
        let file = paths.relative(declared?.filePath, fallback: declared?.fileID)
            .map { locator?.resolved(file: $0, test: key) ?? $0 }
        func done(_ cell: CellResult) -> TestRunResult {
            TestRunResult(key: key, runnerID: observation.runnerID, file: file, cell: cell, line: declared?.line)
        }

        if !observation.unknownEvents.isEmpty {
            let kinds = Array(Set(observation.unknownEvents)).sorted().joined(separator: ", ")
            return done(CellResult(outcome: .infra(raw: "unknown event kind: \(kinds)")))
        }
        let ownIssues = observation.issues.map { recorded in
            ObservedIssue(recorded, declared: declared, fromSuite: false, beforeStart: !observation.started)
        }
        let suiteIssues = observation.suiteIssues.map { suite in
            ObservedIssue(suite.recorded, declared: suite.suiteLocation, fromSuite: true)
        }
        let issues = ownIssues + suiteIssues
        if issues.contains(where: { $0.kind == .unreadable }) {
            return done(CellResult(outcome: .infra(raw: "issue without isFailure or isKnown")))
        }

        let inherited = observation.suiteSkip != nil || observation.suiteCancelled || !issues.isEmpty
        let finished = observation.ended || observation.skipped
            || (!observation.started && inherited && processCompleted)
        guard finished else {
            if processCompleted {
                let raw = observation.started ? "testStarted without testEnded" : "listed but never run"
                return done(CellResult(outcome: .infra(raw: raw)))
            }
            let reason: UnresolvedReason = observation.started
                ? .startedWhenProcessDied : .notStartedWhenProcessDied
            return TestRunResult(
                key: key, runnerID: observation.runnerID, file: file, unresolved: reason, line: declared?.line
            )
        }
        return done(cell(issues, observation, key: key, file: file))
    }

    private func cell(
        _ issues: [ObservedIssue], _ observation: TestObservation, key: TestKey, file: String?
    ) -> CellResult {
        let red = issues.filter { [.failure, .thrown, .timeLimit].contains($0.kind) }
        if !red.isEmpty {
            let declaration = location(observation.declaredLocation, key: key)
                ?? locator?.declaration(of: key, file: file)
            var cell = redCell(red, key: key, file: file, declaration: declaration)
            cell.knownIssues = knownIssues(issues, key: key)
            return cell
        }
        if observation.cancelled || (!observation.started && observation.suiteCancelled) {
            return CellResult(outcome: .cancelled)
        }
        let notRecorded = issues.filter { $0.kind == .knownIssueNotRecorded }
        if !notRecorded.isEmpty {
            return CellResult(outcome: .xpass, issues: notRecorded.map { evidence($0, key: key, site: nil) })
        }
        let known = issues.filter { $0.kind == .known }
        if !known.isEmpty {
            return CellResult(
                outcome: .xfail, issues: known.map { evidence($0, key: key, site: nil) },
                knownIssues: knownIssues(issues, key: key)
            )
        }
        if !observation.started, observation.skipped {
            let evidence = skipEvidence(observation.skipMessages, observation.declaredLocation, key: key)
            return CellResult(outcome: .skipped, issues: evidence)
        }
        if !observation.started, let skip = observation.suiteSkip {
            return CellResult(outcome: .skipped, issues: skipEvidence(skip.messages, skip.location, key: key))
        }
        return CellResult(outcome: .pass)
    }

    /// E3 as amended by E43, among red issues: FAIL(setup), then FAIL@A, then ERROR, then
    /// FAIL(outside). A test whose setup recorded an issue has no trustworthy assertion result
    /// (NO-3: red in setup on old code gives N1i, not N1).
    ///
    /// NO-2: a red issue the runner did not locate is placed at the test's `declaration` (the
    /// stream's test record, else the inventory), with a detail line saying so. Its site is read
    /// from the runner's own location first, so the substitute never makes it `assertion`.
    private func redCell(
        _ red: [ObservedIssue], key: TestKey, file: String?, declaration: IssueLocation?
    ) -> CellResult {
        let evidence = red.map { issue in
            var evidence = switch issue.kind {
            case .thrown:
                evidence(issue, key: key, site: nil)

            case .timeLimit:
                evidence(issue, key: key, site: .outside)

            default:
                evidence(issue, key: key, site: site(of: issue, key: key, file: file))
            }
            if evidence.location == nil, let declaration {
                evidence.location = declaration
                evidence.details.append(Self.declarationDetail)
            }
            return evidence
        }
        let sites = evidence.compactMap(\.site)
        let outcome: Outcome
        if sites.contains(.setup) {
            outcome = .fail(site: .setup)
        } else if sites.contains(.assertion) {
            outcome = .fail(site: .assertion)
        } else if red.contains(where: { $0.kind == .thrown }) {
            outcome = .error
        } else {
            outcome = .fail(site: .outside)
        }
        return CellResult(outcome: outcome, issues: evidence)
    }

    /// E127: the known issues that happened in the tests' own files, and that one didn't happen.
    private func knownIssues(_ issues: [ObservedIssue], key: TestKey) -> KnownIssueRecord? {
        let known = issues.filter { $0.kind == .known }
        let notRecorded = issues.contains { $0.kind == .knownIssueNotRecorded }
        guard notRecorded || !known.isEmpty else {
            return nil
        }
        let happened = known.compactMap { location($0.issue.sourceLocation, key: key) }.filter { place in
            locator?.isTestFile(place.path, test: key) ?? true
        }
        return KnownIssueRecord(happened: happened, notRecorded: notRecorded)
    }

    /// E7: a failure recorded against an enclosing suite is setup; otherwise the locator
    /// decides, and without one every failure reads `outside` (`assertion_site` is then false).
    private func site(of issue: ObservedIssue, key: TestKey, file: String?) -> FailureSite {
        if issue.fromSuite {
            return .setup
        }
        guard let locator else {
            return .outside
        }
        return locator.site(of: location(issue.issue.sourceLocation, key: key), test: key, file: file)
    }

    /// NO-2: a skip's evidence is the runner's skip message, at the skipped declaration.
    private func skipEvidence(
        _ messages: [StreamMessage], _ declared: StreamSourceLocation?, key: TestKey
    ) -> [IssueEvidence] {
        guard let headline = messages.first?.text else {
            return []
        }
        return [IssueEvidence(location: location(declared, key: key), message: headline)]
    }

    private func evidence(_ issue: ObservedIssue, key: TestKey, site: FailureSite?) -> IssueEvidence {
        let headline = issue.messages.first { $0.symbol != "details" }?.text ?? ""
        let details = issue.messages.filter { $0.symbol == "details" }.map(\.text)
        return IssueEvidence(
            location: location(issue.issue.sourceLocation, key: key), message: headline, details: details, site: site
        )
    }

    /// NO-2: a location relative to the package root, else the runner's file ID; a file ID
    /// names the test file of `key`'s module it identifies, when the locator knows one (E90).
    private func location(_ location: StreamSourceLocation?, key: TestKey) -> IssueLocation? {
        guard let location, let line = location.line,
              let path = paths.relative(location.filePath, fallback: location.fileID) else {
            return nil
        }
        let found = IssueLocation(path: path, line: line, column: location.column)
        return locator?.resolved(found, test: key) ?? found
    }
}
