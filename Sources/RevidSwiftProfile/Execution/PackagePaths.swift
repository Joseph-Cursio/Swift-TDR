import Foundation

/// Spells the paths a runner reports relative to the package root, so readings of the same
/// tree in different worktrees agree (NFR-1, §11.3 invariant 2).
struct PackagePaths: Sendable {
    /// The package root as the runner spells it, without a trailing slash; `nil` keeps paths.
    var root: String?
    /// NFR-1, E89: the run's scratch scrub, applied by ``scrub(_:)`` after the root, so a log is
    /// scrubbed before it is bounded (NO-2). `nil` still rewrites SwiftPM's temporary directories
    /// and the machine's roots (E93, E114).
    var run: RunPathScrubber?
    /// E93, E114: the machine's roots scrubbed when ``run`` is `nil` (the run's own otherwise).
    var machineRoots: MachineRoots
    /// D20: the names of the files a target reaches by several paths, given by ``relative(_:fallback:)``.
    var linkedNames: LinkedFileNames

    init(
        root: String?,
        run: RunPathScrubber? = nil,
        machineRoots: MachineRoots = .process,
        linkedNames: LinkedFileNames = .empty
    ) {
        self.run = run
        self.linkedNames = linkedNames
        self.machineRoots = run?.machineRoots ?? machineRoots
        var trimmed = root
        while let value = trimmed, value.count > 1, value.hasSuffix("/") {
            trimmed = String(value.dropLast())
        }
        self.root = trimmed
    }

    /// `path` relative to the root when it lies under it, else `fallback` (the runner's
    /// `Module/File.swift` file ID), else `path` unchanged.
    func relative(_ path: String?, fallback: String? = nil) -> String? {
        if let path, let root {
            for spelling in Self.spellings(of: root) where path.hasPrefix(spelling + "/") {
                return linkedNames.name(of: String(path.dropFirst(spelling.count + 1)))
            }
        }
        return fallback ?? path
    }

    /// `text` with every `<root>/` removed, so a crash line or log names package paths
    /// relative to the root (E10); then the run's scratch directory, the machine's roots and
    /// SwiftPM's temporary directories are scrubbed (``run``, E89, E93, E114), so
    /// ``CellResult/boundedLog(_:)`` never cuts inside a per-run or per-machine path.
    func scrub(_ text: String) -> String {
        var scrubbed = text
        if let root {
            for spelling in Self.spellings(of: root).sorted(by: { $0.count > $1.count }) {
                scrubbed = scrubbed.replacingOccurrences(of: spelling + "/", with: "")
            }
        }
        return run.map { $0.scrub(scrubbed) }
            ?? RunPathScrubber.machinePaths(in: scrubbed, machineRoots: machineRoots)
    }

    /// macOS reports `/tmp` and `/var` under `/private`; accept either spelling.
    private static func spellings(of root: String) -> [String] {
        if root.hasPrefix("/private/") {
            return [root, String(root.dropFirst("/private".count))]
        }
        return [root, "/private" + root]
    }
}
