import Foundation
import TDReviewCore

/// The corpus steps a command line calls: each reads and writes the ``CorpusStore`` and talks to the
/// network only through a ``CorpusHost``.
public enum CorpusOperations {
    /// The frame's source repository.
    public static let packageListRepository = "SwiftPackageIndex/PackageList"

    /// `corpus frame`: fetches `packages.json` at a pinned commit, screens every URL and writes
    /// `frame.json` and `frame-repos.jsonl`. Refuses once any draw exists (the frame is frozen), and
    /// refuses to replace a frame without `force`.
    @discardableResult
    public static func buildFrame(
        _ request: FrameRequest,
        host: any CorpusHost,
        store: CorpusStore,
        identity: ToolIdentity
    ) throws -> CorpusFrame {
        guard request.windowDays > 0 else {
            throw CorpusError.invalidInput("--window-days must be positive")
        }
        try requireClosedWindow(ending: request.asOf, today: request.today)
        guard try store.readLedger().draws.isEmpty, try store.drawDirectoryNames().isEmpty else {
            throw CorpusError.refusal("a draw exists, so the frame is frozen")
        }
        guard request.force || !store.exists(store.frameURL) else {
            throw CorpusError.refusal("\(store.relativePath(store.frameURL)) exists; pass --force to replace it")
        }
        let contamination = try store.readContamination()
        let commit = try request.packagelistCommit ?? currentPackageListCommit(host: host)
        guard isFullCommit(commit) else {
            throw CorpusError.invalidInput("a package-list commit is 40 lowercase hex digits, not \(commit)")
        }
        let bytes = try host.raw(
            path: "repos/\(packageListRepository)/contents/packages.json?ref=\(commit)",
            accept: "application/vnd.github.raw"
        )
        let settings = FrameSettings(
            packagelistCommit: commit,
            packagesSha256: ContentHash.sha256(bytes),
            asOf: request.asOf,
            windowDays: request.windowDays,
            seed: request.seed ?? "PackageList@\(commit)",
            tuningPermille: request.tuningPermille,
            contamination: contamination.repositories
        )
        let result = try FrameBuilder.build(
            urls: try FrameBuilder.urls(fromPackageList: bytes), settings: settings, identity: identity, host: host
        )
        try store.writeFrame(result)
        return result
    }

    /// Throws ``CorpusError/refusal(_:)`` unless the window ending on `end` has closed: its last day is
    /// before `today` (nil: not checked). Pull-request files are fetched per repository whenever a draw
    /// first selects it, possibly months apart, so a window still in progress would make the population
    /// depend on when each was fetched.
    static func requireClosedWindow(ending end: CorpusDay, today: CorpusDay?) throws {
        guard let today, end >= today else {
            return
        }
        throw CorpusError.refusal(
            "the window ends on \(end), which is not before today (\(today), UTC); --as-of must be a past day so "
                + "every repository's pull requests are complete for the window"
        )
    }

    /// The current `main` commit of the package list.
    static func currentPackageListCommit(host: any CorpusHost) throws -> String {
        let data = try host.raw(
            path: "repos/\(packageListRepository)/commits/main", accept: "application/vnd.github.sha"
        )
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether `text` is a full lowercase SHA-1 object name.
    static func isFullCommit(_ text: String) -> Bool {
        text.count == 40 && text.allSatisfy { "0123456789abcdef".contains($0) }
    }
}
