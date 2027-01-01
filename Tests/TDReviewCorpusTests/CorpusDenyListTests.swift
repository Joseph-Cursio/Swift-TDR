import Foundation
import TDReviewCore
@testable import TDReviewCorpus
import TDReviewSwiftProfile
import Testing

@Suite("FI-9: corpus output templates carry no bill-of-health wording")
struct CorpusDenyListTests {
    /// Every string literal in `Sources/TDReviewCorpus`, `Sources/corpus` and the screen facade
    /// (`Sources/TDReviewSwiftProfile/Corpus`): the fixed part of every message, file value and sheet
    /// column the tool can write.
    private static func literals() throws -> [String] {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 {
            root = root.deletingLastPathComponent()
        }
        let sources = root.appendingPathComponent("Sources")
        let pattern = try NSRegularExpression(pattern: #""(?:[^"\\\n]|\\.)*""#)
        var found: [String] = []
        for target in ["TDReviewCorpus", "corpus", "TDReviewSwiftProfile/Corpus"] {
            let directory = sources.appendingPathComponent(target)
            let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
            while let url = enumerator?.nextObject() as? URL {
                guard url.pathExtension == "swift" else {
                    continue
                }
                let text = try String(contentsOf: url, encoding: .utf8)
                let range = NSRange(text.startIndex..., in: text)
                found += pattern.matches(in: text, range: range).compactMap { match in
                    Range(match.range, in: text).map { String(text[$0]) }
                }
            }
        }
        return found
    }

    @Test("Every string literal of the corpus sources passes the deny list")
    func sourceLiterals() throws {
        let literals = try Self.literals()
        #expect(literals.count > 50)
        for literal in literals {
            #expect(DenyList.violations(in: literal).isEmpty, "\(literal)")
        }
    }

    @Test("Sheet columns and composed error messages pass the deny list")
    func composed() {
        let errors: [CorpusError] = [
            .refusal("a draw exists, so the frame is frozen"),
            .missingInput("prs/1.json has not been fetched (offline)"),
            .invalidInput("x"),
            .host("gh api exited 1: no message"),
        ]
        let fetch = FetchReport(name: "d1", repositories: [
            FetchedRepository(
                databaseId: 1, nameWithOwner: "owner/repo", action: .failed, detail: "git clone failed (exit 128)",
                pullRequests: [
                    FetchedPullRequest(
                        id: "owner/repo#1", pullRef: false, missingCommits: ["abc"], missingSubmodules: []
                    ),
                ]
            ),
        ])
        let values = ScreenStrata.all + MergeMethod.allCases.map(\.rawValue)
            + ScreenStatus.allCases.map(\.rawValue) + StaticComparison.allCases.map(\.rawValue)
            + BuildStatus.allCases.map(\.rawValue) + BuildCause.allCases.map(\.rawValue)
        for text in RunSheet.columns + errors.map(\.description) + fetch.lines + values {
            #expect(DenyList.violations(in: text).isEmpty, "\(text)")
        }
    }
}
