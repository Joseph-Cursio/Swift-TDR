import ArgumentParser
import Foundation
import RevidCore

/// `revid clean` (NFR-7): removes workspaces a killed or `--keep-workspaces` run left behind,
/// and SwiftPM's lock files for them. A run whose owning revid process is still running is
/// left alone.
struct CleanCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "clean",
        abstract: "Remove the arm workspaces, logs and homes that revid pr left in the temporary directory."
    )

    /// Where `revid pr` puts each run's scratch directory.
    static var scratchRoot: String {
        FileManager.default.temporaryDirectory.appendingPathComponent("revid-arms", isDirectory: true).path
    }

    func run() throws {
        let root = Self.scratchRoot
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []).sorted()
        let live = Set(names.filter { ScratchRuns.isLive(root + "/" + $0) })
        for name in names where !live.contains(name) {
            try FileManager.default.removeItem(atPath: root + "/" + name)
        }
        let temporary = FileManager.default.temporaryDirectory.path
        var locks = 0
        for name in ScratchRuns.runsWithLockFiles(in: temporary).subtracting(live) {
            for lock in ScratchRuns.lockFiles(ofRun: name, in: temporary) {
                try? FileManager.default.removeItem(atPath: lock)
                locks += 1
            }
        }
        let removed = names.count - live.count
        var summary = "removed \(removed) run director\(removed == 1 ? "y" : "ies") from \(root)"
        if locks > 0 {
            summary += " and \(locks) SwiftPM lock file\(locks == 1 ? "" : "s")"
        }
        if !live.isEmpty {
            summary += "; left \(live.count) that a running revid owns"
        }
        print(summary)
    }
}
