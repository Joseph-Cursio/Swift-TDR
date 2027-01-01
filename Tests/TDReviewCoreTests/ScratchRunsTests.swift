import Foundation
import TDReviewCore
import Testing

/// NFR-7, E13: which run directories `td-review clean` may remove, and SwiftPM's lock files.
@Suite("Scratch runs: owners, liveness and SwiftPM lock files")
struct ScratchRunsTests {
    private static func directory() -> String {
        FileManager.default.temporaryDirectory.appendingPathComponent("td-review-runs-\(UUID().uuidString)").path
    }

    @Test("A run without an owner file, or whose owner is gone or is not TD-Review, is not live")
    func liveness() throws {
        let run = Self.directory()
        defer { try? FileManager.default.removeItem(atPath: run) }
        try FileManager.default.createDirectory(atPath: run, withIntermediateDirectories: true)
        #expect(!ScratchRuns.isLive(run))
        try Data("99999999\n".utf8).write(to: URL(fileURLWithPath: run).appendingPathComponent("owner.pid"))
        #expect(!ScratchRuns.isLive(run))
        // launchd is running, but it is not TD-Review.
        try Data("1\n".utf8).write(to: URL(fileURLWithPath: run).appendingPathComponent("owner.pid"))
        #expect(!ScratchRuns.isLive(run))
        try ScratchRuns.claim(run)
        let owner = try String(contentsOfFile: run + "/owner.pid", encoding: .utf8)
        #expect(owner.hasPrefix("\(getpid()) "))
    }

    @Test("Lock files are found per run by the scratch path SwiftPM folds into their names")
    func lockFiles() throws {
        let temporary = Self.directory()
        defer { try? FileManager.default.removeItem(atPath: temporary) }
        try FileManager.default.createDirectory(atPath: temporary, withIntermediateDirectories: true)
        let names = [
            "_private_var_T_td-review-arms_RUN1_R00_workspace_.build.lock",
            "_private_var_T_td-review-arms_RUN1_R11_workspace_.build_workspace-state.json.lock",
            "_private_var_T_td-review-arms_RUN2_R00_workspace_.build.lock",
            "unrelated.lock",
        ]
        for name in names {
            FileManager.default.createFile(atPath: temporary + "/" + name, contents: Data())
        }
        #expect(ScratchRuns.runsWithLockFiles(in: temporary) == ["RUN1", "RUN2"])
        #expect(ScratchRuns.lockFiles(ofRun: "RUN1", in: temporary).map { URL(fileURLWithPath: $0).lastPathComponent }
            == Array(names.prefix(2)))
    }
}
