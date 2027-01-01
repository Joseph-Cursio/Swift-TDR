import Foundation
import TDReviewCore

/// What each `corpus` subcommand prints after it ran (E107): counts and the files written, never a
/// repository's own text beyond names already in the corpus files. Counts come in the enums'
/// declaration order or sorted by key, so the lines are the same on every run (NFR-1).
public enum CommandSummary {
    /// `corpus frame`: the source, the window, the exclusions and the split.
    public static func frame(_ frame: CorpusFrame, store: CorpusStore) -> [String] {
        let header = frame.header
        let counts = header.counts
        let excluded = RepoExclusion.allCases.map { "\($0.rawValue) \(counts.byExclusion[$0.rawValue] ?? 0)" }
        return [
            "frame: \(header.urlCount) package URLs at \(header.source)@\(header.packagelistCommit) "
                + "(packages.json sha256 \(header.packagesSha256.prefix(12)))",
            "window: \(header.windowStart) to \(header.windowEnd) (\(header.windowDays) days); seed \(header.seed)",
            "eligible \(counts.byStatus[RepoStatus.eligible.rawValue] ?? 0), "
                + "excluded \(counts.byStatus[RepoStatus.excluded.rawValue] ?? 0) "
                + "(\(excluded.joined(separator: ", ")))",
            "split: " + CorpusSplit.allCases.map { "\($0.rawValue) \(counts.bySplit[$0.rawValue] ?? 0)" }
                .joined(separator: ", ") + " (contamination \(counts.contamination))",
            "wrote \(store.relativePath(store.frameURL)) and \(store.relativePath(store.frameReposURL))",
        ]
    }

    /// `corpus draw`: the draw's size and the files written.
    public static func draw(_ draw: DrawDocument, store: CorpusStore) -> [String] {
        let contributing = draw.repos.count { $0.prsDrawn > 0 }
        let unavailable = draw.repos.compactMap { repo -> String? in
            guard let reason = repo.unavailable else {
                return nil
            }
            return "unavailable: \(repo.nameWithOwner) (\(repo.databaseId)), \(reason.rawValue); drawn with 0 pull "
                + "requests available"
        }
        return unavailable + [
            "draw \(draw.name) (\(draw.split.rawValue), seed \(draw.seed)): \(draw.prs.count) pull requests from "
                + "\(contributing) of \(draw.repos.count) drawn repositories (m \(draw.repoCount), k \(draw.perRepo), "
                + "\(draw.reposInSplit) in the split)",
            "wrote \(store.relativePath(store.drawFile(draw.name, "draw.json"))) and "
                + "\(store.relativePath(store.drawFile(draw.name, "sheet.tsv"))); appended to "
                + store.relativePath(store.ledgerURL),
        ]
    }

    /// `corpus draw --replay`: whether the recomputed bytes equal the committed `recorded` ones, and
    /// when not, the first line that differs.
    public static func replay(_ replay: DrawReplay, recorded: Data) -> [String] {
        guard !replay.matches else {
            return ["draw \(replay.name): the recomputed draw.json is byte-identical to the committed one"]
        }
        var frameLine = replay.frameMatches ? [] : [
            "draw \(replay.name): the frame differs from the one its ledger entry recorded (the frame is frozen once a "
                + "draw exists)",
        ]
        if let reason = replay.recomputeError {
            frameLine.append("draw \(replay.name): it cannot be recomputed under the current frame: \(reason)")
        }
        guard replay.recomputed != recorded else {
            return frameLine
        }
        let mine = lines(of: replay.recomputed)
        let theirs = lines(of: recorded)
        let index = zip(mine, theirs).enumerated().first { $0.element.0 != $0.element.1 }?.offset
            ?? min(mine.count, theirs.count)
        return frameLine + [
            "draw \(replay.name): the recomputed draw.json differs from the committed one at line \(index + 1)",
            "  committed:  \(index < theirs.count ? clipped(theirs[index]) : "(end of file)")",
            "  recomputed: \(index < mine.count ? clipped(mine[index]) : "(end of file)")",
        ]
    }

    /// `corpus fetch`: the report's lines, then the count of pull requests with objects the remote does not
    /// have and, apart from it, what could not be fetched, by name.
    public static func fetch(_ report: FetchReport) -> [String] {
        let total = report.repositories.reduce(0) { $0 + $1.pullRequests.count }
        var output = report.lines + [
            "fetch \(report.name): \(report.repositories.count) repositories, \(total) pull requests, "
                + "\(report.pullRequestsMissingObjects.count) with objects the remote does not have",
        ]
        let repositories = report.unfetchedRepositories
        if !repositories.isEmpty {
            let affected = repositories.reduce(0) { $0 + $1.pullRequests.count }
            output.append("not fetched: \(repositories.count) of the repositories, with \(affected) pull requests: "
                + repositories.map(\.nameWithOwner).joined(separator: ", "))
        }
        let pullRequests = report.unfetchedPullRequests
        if !pullRequests.isEmpty {
            output.append("not fetched in full: \(pullRequests.count) of the other repositories' pull requests: "
                + pullRequests.map(\.id).joined(separator: ", "))
        }
        if report.exitStatus != .completed {
            output.append("run corpus fetch again before corpus screen: nothing says whether the remote has what was "
                + "not fetched")
        }
        return output
    }

    /// `corpus screen`: pull requests per screen status, the ones not fetched by name, the built pull
    /// requests whose landed pair the screen moved (`build`, when given), and the files written.
    public static func screen(_ screen: ScreenDocument, store: CorpusStore, build: BuildDocument? = nil) -> [String] {
        let counts = ScreenStatus.allCases.map { status in
            "\(status.rawValue) \(screen.prs.count { $0.status == status })"
        }
        let unfetched = screen.prs.filter { $0.status == .notFetched }.map(\.id)
        let again = unfetched.isEmpty ? [] : [
            "not fetched, so not screened (run corpus fetch, then corpus screen again): "
                + unfetched.joined(separator: ", "),
        ]
        return stalePairs(build: build, screen: screen) + [
            "screen \(screen.name): " + counts.joined(separator: ", "),
        ] + again + [
            "wrote \(store.relativePath(store.drawFile(screen.name, "screen.json"))) and "
                + store.relativePath(store.drawFile(screen.name, "sheet.tsv")),
        ]
    }

    /// `corpus build`: the entries built on another landed pair than `screen`'s (when given), pull
    /// requests per build status, causes per side, and the files written.
    public static func build(_ build: BuildDocument, store: CorpusStore, screen: ScreenDocument? = nil) -> [String] {
        let counts = BuildStatus.allCases.map { status in
            "\(status.rawValue) \(build.prs.count { $0.status == status })"
        }
        var output = stalePairs(build: build, screen: screen)
        output.append("build \(build.name): " + counts.joined(separator: ", "))
        for (side, cause) in [("base", \BuildEntry.causeBase), ("head", \BuildEntry.causeHead)] {
            let causes = BuildCause.allCases.compactMap { kind -> String? in
                let count = build.prs.count { $0[keyPath: cause] == kind }
                return count == 0 ? nil : "\(kind.rawValue) \(count)"
            }
            if !causes.isEmpty {
                output.append("causes (\(side)): " + causes.joined(separator: ", "))
            }
        }
        output.append(
            "wrote \(store.relativePath(store.drawFile(build.name, "build.json"))), "
                + "\(store.relativePath(store.drawFile(build.name, "build-timing.json"))) and "
                + store.relativePath(store.drawFile(build.name, "sheet.tsv"))
        )
        return output
    }

    /// `corpus sheet`: the sheet written and its row count.
    public static func sheet(_ name: String, rows: Int, store: CorpusStore) -> [String] {
        ["wrote \(store.relativePath(store.drawFile(name, "sheet.tsv"))) (\(rows) pull requests)"]
    }

    /// `corpus ledger`: one line per draw in creation order, with its pull-request count (`-` when its
    /// `draw.json` is missing) and whether it was opened.
    public static func ledger(_ ledger: Ledger, store: CorpusStore) throws -> [String] {
        guard !ledger.draws.isEmpty else {
            return ["no draws in \(store.ledgerURL.path)"]
        }
        let header = ["name", "split", "m", "k", "prs", "opened"]
        var rows = [header]
        for entry in ledger.draws {
            let prs = store.exists(store.drawFile(entry.name, "draw.json"))
                ? String(try store.readDraw(entry.name).prs.count) : "-"
            let commit = entry.openedRevidCommit.map { String($0.prefix(12)) } ?? "-"
            let opened = entry.opened ? "yes (TD-Review \(commit))"
                : "no"
            rows.append([entry.name, entry.split.rawValue, String(entry.repos), String(entry.perRepo), prs, opened])
        }
        let widths = header.indices.map { column in rows.map { $0[column].count }.max() ?? 0 }
        return rows.map { row in
            row.indices.map { column in
                column == row.count - 1 ? row[column]
                    : row[column].padding(toLength: widths[column], withPad: " ", startingAt: 0)
            }
            .joined(separator: "  ")
        }
    }

    /// One `stale-pair:` line per build entry recorded for another landed pair than the screen's, in
    /// draw order (none without both documents).
    static func stalePairs(build: BuildDocument?, screen: ScreenDocument?) -> [String] {
        guard let build, let screen else {
            return []
        }
        let screened = Dictionary(screen.prs.map { ($0.id, $0) }) { first, _ in first }
        return build.prs.compactMap { entry in
            guard entry.builtPairDiffers(from: screened[entry.id]), let base = entry.landedBase,
                  let head = entry.landedHead else {
                return nil
            }
            let now = screened[entry.id].map { screen in
                "\((screen.landedBase ?? "-").prefix(12))..\((screen.landedHead ?? "-").prefix(12))"
            } ?? "-"
            return "stale-pair: \(entry.id) was built on \(base.prefix(12))..\(head.prefix(12)), the screen now reads "
                + "\(now); a tuning draw rebuilds it, an evaluation draw keeps the recorded pair"
        }
    }

    private static func lines(of data: Data) -> [String] {
        var lines = (String(bytes: data, encoding: .utf8) ?? "").components(separatedBy: "\n")
        if let last = lines.last, last.isEmpty {
            lines.removeLast()
        }
        return lines
    }

    private static func clipped(_ line: String) -> String {
        line.count > 160 ? String(line.prefix(160)) + "..." : line
    }
}
