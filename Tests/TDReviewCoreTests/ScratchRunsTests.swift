import Foundation
import TDReviewCore
import Testing

/// NFR-7, E13: which run directories `td-review clean` may remove.
@Suite("Scratch runs: owners and liveness")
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
}
