import Foundation
import TDReviewCore
import Testing

/// EX-10, E102: `td-review locale-probe <file>`, the hidden subcommand `td-review pr` starts once per run for
/// the fingerprint's locale.
@Suite("td-review locale-probe: the hidden probe subcommand (EX-10, E102)")
struct LocaleProbeCLITests {
    @Test("It writes Locale.current and the sample to its file, prints nothing and exits 0")
    func writesTheFile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-locale-probe-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let output = directory.appendingPathComponent("out.json")

        let run = try CLIRun.tdReview(["locale-probe", output.path])
        #expect(run.status == ExitStatus.completed.rawValue, "\(run.stderr)")
        #expect(run.stdout.isEmpty)
        #expect(run.stderr.isEmpty)
        let data = try Data(contentsOf: output)
        let report = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect((report["identifier"] as? String)?.isEmpty == false)
        #expect((report["sample"] as? String)?.isEmpty == false)
        #expect(report["runnerSettings"] is [Any])
    }

    @Test("It is not listed in td-review --help")
    func hidden() throws {
        let run = try CLIRun.tdReview(["--help"])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(run.stdout.contains("classify"))
        #expect(!run.stdout.contains("locale-probe"))
    }
}
