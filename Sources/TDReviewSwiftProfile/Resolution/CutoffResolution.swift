import Foundation
import TDReviewCore

/// EX-10, SW-9: resolves a workspace whose revision has no committed `Package.resolved` under
/// the resolution cutoff. Runs only in an exported workspace, never the checkout (NFR-4), and
/// every command runs under ``SupervisedProcess``.
///
/// 1. `swift package resolve` gives the unbounded graph, transitive packages included, and a
///    mirror of each repository under `.build/repositories`.
/// 2. Each pin dated after the cutoff moves to ``pick(tags:ceiling:cutoff:excluding:)``'s tag
///    (a version pin) or to the branch's last commit by the cutoff (`git rev-list --before`).
///    A bare revision pin stays.
/// 3. The rewritten `Package.resolved` is resolved again. A pin SwiftPM moves (its requirement
///    rejects the version) is excluded and the next older tag tried, up to ``maxRounds``
///    rounds; what is still dated after the cutoff is ``CutoffOutcome/unmet``.
///
/// The hybrid arm builds in the same workspace, so R01 and R10 inherit the production
/// revision's cutoff pins (SW-9).
struct CutoffResolution {
    static let maxRounds = 3

    let packageRoot: String
    let cutoff: ResolutionCutoff
    let logDirectory: String
    /// Seconds a command may print nothing before it is stopped.
    let inactivityTimeout: Double
    /// NFR-13: what each command gets; resolving runs the revision's manifest.
    let environment: [String: String]
    private var commands = 0
    /// The versions the unbounded resolution chose, by identity: no pick goes above them.
    private var ceilings: [String: SemanticVersion] = [:]
    /// Versions SwiftPM moved away from, by identity.
    private var rejected: [String: Set<SemanticVersion>] = [:]
    private var tagCache: [String: [DependencyTag]] = [:]

    init(
        packageRoot: String,
        cutoff: ResolutionCutoff,
        logDirectory: String,
        inactivityTimeout: Double,
        environment: [String: String]
    ) {
        self.packageRoot = packageRoot
        self.cutoff = cutoff
        self.logDirectory = logDirectory
        self.inactivityTimeout = inactivityTimeout
        self.environment = environment
    }

    /// EX-10: the newest release tag dated on or before the cutoff's last second (UTC), not above
    /// `ceiling` (the version the unbounded resolution chose) and not in `excluding`. Tags that are
    /// not versions, and pre-releases, are skipped; `nil` when no tag qualifies.
    static func pick(
        tags: [DependencyTag],
        ceiling: SemanticVersion?,
        cutoff: ResolutionCutoff,
        excluding: Set<SemanticVersion> = []
    ) -> (tag: DependencyTag, version: SemanticVersion)? {
        let eligible = tags.compactMap { tag -> (tag: DependencyTag, version: SemanticVersion)? in
            guard tag.date <= cutoff.endOfDay, let version = SemanticVersion(tag: tag.name), !version.isPrerelease,
                  !excluding.contains(version), ceiling.map({ !($0 < version) }) ?? true
            else {
                return nil
            }
            return (tag, version)
        }
        // Newest version first; between two spellings of one version, the name sorts (NFR-1).
        return eligible.max { lhs, rhs in
            lhs.version != rhs.version ? lhs.version < rhs.version : lhs.tag.name > rhs.tag.name
        }
    }

    /// Resolves the workspace under the cutoff and rewrites its `Package.resolved`; `nil` when the
    /// package pins nothing (SwiftPM writes no file for a package without dependencies), so there is
    /// no cutoff to record.
    mutating func apply() -> CutoffOutcome? {
        var outcome = CutoffOutcome(cutoff: cutoff)
        let path = FilePath.join(packageRoot, ResolvedFile.name)
        guard resolve() else {
            outcome.failure = "swift package resolve failed"
            return outcome
        }
        guard let unbounded = ResolvedFile(path: path), !unbounded.isEmpty else {
            return nil
        }
        ceilings = unbounded.pins.compactMapValues { $0.version.flatMap { SemanticVersion(tag: $0) } }
        var unmet: Set<String> = []
        for _ in 0..<Self.maxRounds {
            guard var file = ResolvedFile(path: path) else {
                break
            }
            let plan = plan(file.pins)
            unmet = plan.unmet
            guard !plan.updates.isEmpty else {
                break
            }
            file.update(plan.updates)
            guard (try? file.write(to: path)) != nil, resolve(), let after = ResolvedFile(path: path) else {
                outcome.failure = "swift package resolve failed on the cutoff pins"
                return outcome
            }
            // A pin SwiftPM moved: its requirements reject the version, so the next round skips it.
            for (identity, wanted) in plan.updates where after.pins[identity] != wanted {
                if let version = wanted.version.flatMap({ SemanticVersion(tag: $0) }) {
                    rejected[identity, default: []].insert(version)
                }
            }
        }
        let resolved = ResolvedFile(path: path)?.pins ?? [:]
        let late = resolved.filter { isLate($0.value, tags: tagCache[$0.key] ?? []) }.keys
        outcome.pins = resolved.values.sorted { $0.identity < $1.identity }
        outcome.unmet = unmet.union(late).filter { resolved[$0] != nil }.sorted()
        return outcome
    }

    /// One round's moves, and the pins no tag dated by the cutoff can replace.
    private mutating func plan(_ pins: [String: ResolvedPin]) -> (updates: [String: ResolvedPin], unmet: Set<String>) {
        var updates: [String: ResolvedPin] = [:]
        var unmet: Set<String> = []
        for (identity, pin) in pins.sorted(by: { $0.key < $1.key }) {
            let known = tagCache[identity] ?? tags(for: pin)
            tagCache[identity] = known
            switch target(for: pin, tags: known, ceiling: ceilings[identity], rejected: rejected[identity] ?? []) {
            case .keep:
                break

            case .unmet:
                unmet.insert(identity)

            case let .move(moved):
                updates[identity] = moved
            }
        }
        return (updates, unmet)
    }

    // MARK: - One pin

    private enum Target {
        case keep, unmet
        case move(ResolvedPin)
    }

    /// What one pin becomes: kept when it is dated by the cutoff (or is a bare revision).
    private mutating func target(
        for pin: ResolvedPin, tags: [DependencyTag], ceiling: SemanticVersion?, rejected: Set<SemanticVersion>
    ) -> Target {
        if let version = pin.version {
            guard let current = SemanticVersion(tag: version),
                  let tag = tags.first(where: { SemanticVersion(tag: $0.name) == current }),
                  tag.date > cutoff.endOfDay || rejected.contains(current)
            else {
                return .keep
            }
            let limit = ceiling.map { min($0, current) } ?? current
            guard let picked = Self.pick(tags: tags, ceiling: limit, cutoff: cutoff, excluding: rejected) else {
                return .unmet
            }
            var moved = pin
            moved.version = picked.version.description
            moved.revision = picked.tag.revision
            return .move(moved)
        }
        guard pin.branch != nil, let repository = repository(for: pin) else {
            return .keep
        }
        let output = git(["rev-list", "-1", "--before=\(cutoff.gitDate)", pin.revision], in: repository)
        guard let revision = output?.split(separator: "\n").last.map(String.init), revision.count >= 40 else {
            return .unmet
        }
        guard revision != pin.revision else {
            return .keep
        }
        var moved = pin
        moved.revision = revision
        return .move(moved)
    }

    /// Whether a version pin's tag is dated after the cutoff (a branch pin was moved by date).
    private func isLate(_ pin: ResolvedPin, tags: [DependencyTag]) -> Bool {
        guard let version = pin.version.flatMap({ SemanticVersion(tag: $0) }) else {
            return false
        }
        return tags.first { SemanticVersion(tag: $0.name) == version }.map { $0.date > cutoff.endOfDay } ?? false
    }

    // MARK: - Repositories

    /// The tags of `pin`'s repository mirror, or none when SwiftPM left no mirror for it.
    private mutating func tags(for pin: ResolvedPin) -> [DependencyTag] {
        guard let repository = repository(for: pin) else {
            return []
        }
        let output = git(["for-each-ref", "refs/tags", "--format=\(DependencyTag.format)"], in: repository)
        return DependencyTag.parse(output ?? "")
    }

    /// The mirror under `.build/repositories` whose origin is `pin`'s location.
    private func repository(for pin: ResolvedPin) -> String? {
        let mirrors = FilePath.join(packageRoot, ".build/repositories")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: mirrors))?.sorted() ?? []
        let wanted = Self.normalised(pin.location)
        return names.map { FilePath.join(mirrors, $0) }.first { mirror in
            let config = (try? String(contentsOfFile: FilePath.join(mirror, "config"), encoding: .utf8)) ?? ""
            return config.split(separator: "\n").contains { line in
                let parts = line.split(separator: "=", maxSplits: 1)
                return parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces) == "url"
                    && Self.normalised(String(parts[1])) == wanted
            }
        }
    }

    /// A location compared without scheme `file://`, trailing `/` or `.git`, and case.
    static func normalised(_ location: String) -> String {
        var text = location.trimmingCharacters(in: .whitespaces).lowercased()
        if text.hasPrefix("file://") {
            text.removeFirst("file://".count)
        }
        while text.hasSuffix("/") {
            text.removeLast()
        }
        if text.hasSuffix(".git") {
            text.removeLast(".git".count)
        }
        return text
    }

    // MARK: - Commands

    /// `swift package resolve` in the workspace; whether it succeeded.
    private mutating func resolve() -> Bool {
        run("swift", ["package", "resolve"], in: packageRoot, label: "resolve") != nil
    }

    /// `git` in a mirror; its output, or `nil` when it failed.
    private mutating func git(_ arguments: [String], in directory: String) -> String? {
        run("git", arguments, in: directory, label: "git")
    }

    /// One supervised command; its log (standard output and error), or `nil` when it failed.
    private mutating func run(_ executable: String, _ arguments: [String], in directory: String, label: String)
        -> String? {
        commands += 1
        let log = FilePath.join(logDirectory, "resolution/\(commands)-\(label).log")
        try? FileManager.default.createDirectory(atPath: FilePath.parent(log), withIntermediateDirectories: true)
        let outcome = try? SupervisedProcess.run(ProcessRequest(
            executable: executable, arguments: arguments, environment: environment,
            directory: directory, logPath: log, inactivityTimeout: inactivityTimeout
        ))
        guard let outcome, outcome.termination.succeeded, !outcome.timedOut else {
            return nil
        }
        return FileManager.default.contents(atPath: log).flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
    }
}
