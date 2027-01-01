import Foundation
import TDReviewCore

/// The tool a frame, draw, screen or build was made with: TD-Review's git commit and whether its tracked
/// tree was dirty, the rule table's fingerprint (as ``FindingsEngine`` computes it), and for screens
/// and builds the toolchain's `swift --version` line. §13.3 reads a rule changed after a draw only on
/// the next draw, so each draw records the table it was drawn under.
public struct ToolIdentity: Codable, Hashable, Sendable {
    /// `git rev-parse HEAD` of the TD-Review checkout the corpus tool runs in (never read from a TD-Review
    /// binary, whose `--version` names no commit).
    public var revidCommit: String
    /// Whether that repository had tracked changes other than to the files the corpus commands write
    /// themselves (``CorpusStore/outputPaths``, which say nothing about TD-Review's code). An edited
    /// `revid.yml` or `contamination.json` makes it dirty: they are inputs.
    public var revidDirty: Bool
    /// The rule table's fingerprint: the first 12 hex digits of SHA-256 of the rule catalogue text.
    public var ruleTable: String
    /// The first line of `swift --version`, when recorded.
    public var toolchainLine: String?

    /// An identity of the given values.
    public init(revidCommit: String, revidDirty: Bool, ruleTable: String, toolchainLine: String? = nil) {
        self.revidCommit = revidCommit
        self.revidDirty = revidDirty
        self.ruleTable = ruleTable
        self.toolchainLine = toolchainLine
    }

    /// The identity of the TD-Review repository containing `path`, with the toolchain line when `toolchain`.
    /// Tracked changes to the files or under the directories `excluded` names (the corpus outputs) do
    /// not make it dirty.
    public static func current(
        repositoryContaining path: String,
        toolchain: Bool,
        excluding excluded: [URL] = [],
        runner: any CommandRunner = ProcessCommandRunner()
    ) throws -> Self {
        let repository = try GitRepository.discover(containing: path)
        let prefixes = excluded.compactMap { relativePrefix(of: $0, under: repository.root) }
        let dirty = try repository.dirtyTrackedPaths().filter { changed in
            !prefixes.contains { changed == $0 || changed.hasPrefix($0 + "/") }
        }
        return Self(
            revidCommit: try repository.resolveCommit("HEAD"),
            revidDirty: !dirty.isEmpty,
            ruleTable: try ruleTableFingerprint(),
            toolchainLine: toolchain ? try toolchainLine(runner: runner) : nil
        )
    }

    /// `directory`'s path relative to the repository root `root` (symbolic links resolved in both), or
    /// nil when it is not under the root. The root itself gives nil: excluding it would hide everything.
    static func relativePrefix(of directory: URL, under root: String) -> String? {
        let base = URL(fileURLWithPath: root).resolvingSymlinksInPath().standardizedFileURL.path
        let path = directory.resolvingSymlinksInPath().standardizedFileURL.path
        guard path.hasPrefix(base + "/") else {
            return nil
        }
        return String(path.dropFirst(base.count + 1))
    }

    /// The standard rule table's fingerprint, as `FindingsEngine` writes it into a report.
    public static func ruleTableFingerprint() throws -> String {
        let table: RuleTable
        do {
            table = try RuleTable.standard()
        } catch {
            throw CorpusError.invalidInput("the rule table does not load: \(error.description)")
        }
        return String(ContentHash.sha256(RuleCatalogue.text(table)).prefix(12))
    }

    /// The first line of `swift --version`.
    public static func toolchainLine(runner: any CommandRunner) throws -> String {
        let output = try runner.run(["swift", "--version"], standardInput: nil, environment: ["LC_ALL": "C"])
        let text = (String(bytes: output.stdout, encoding: .utf8) ?? "") + output.stderr
        guard output.exitStatus == 0,
              let line = text.split(whereSeparator: \.isNewline).first.map(String.init), !line.isEmpty else {
            throw CorpusError.missingInput("swift --version printed no version (exit \(output.exitStatus))")
        }
        return line.trimmingCharacters(in: .whitespaces)
    }
}
