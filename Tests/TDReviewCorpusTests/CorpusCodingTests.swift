import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("NFR-1: corpus files are written byte for byte the same; days are UTC calendar days")
struct CorpusCodingTests {
    @Test("JSON documents have sorted snake_case keys, unescaped slashes and a trailing newline")
    func json() throws {
        let data = try CorpusCoding.json(CorpusFixtures.repo(5))
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(text.hasSuffix("}\n"))
        #expect(text.contains("\"name_with_owner\""))
        #expect(text.contains("https://github.com/owner5"))
        let keys = text.split(separator: "\n").compactMap { line -> String? in
            guard let start = line.firstIndex(of: "\""),
                  let end = line[line.index(after: start)...].firstIndex(of: "\"") else {
                return nil
            }
            return String(line[line.index(after: start)..<end])
        }
        #expect(keys == keys.sorted())
        #expect(try CorpusCoding.decode(FrameRepo.self, from: data) == CorpusFixtures.repo(5))
    }

    @Test("JSON Lines hold one compact object per line and read back")
    func jsonLines() throws {
        let repos = [CorpusFixtures.repo(1), CorpusFixtures.repo(2)]
        let data = try CorpusCoding.jsonLines(repos)
        let lines = String(bytes: data, encoding: .utf8)?.split(separator: "\n") ?? []
        #expect(lines.count == 2)
        #expect(lines.allSatisfy { $0.hasPrefix("{\"database_id\":") })
        #expect(try CorpusCoding.decodeLines(FrameRepo.self, from: data) == repos)
    }

    @Test("A draw document round-trips with its m and k keys")
    func drawKeys() throws {
        let repos = [CorpusFixtures.repo(1)]
        let draw = try DrawSelector.draw(
            frame: CorpusFixtures.frame(repos),
            pullRequestFiles: [1: CorpusFixtures.pullRequestFile(repos[0], ordinary: 2)],
            earlierDraws: [],
            parameters: DrawParameters(name: "m1", split: .evaluation, repos: 1, perRepo: 1, seed: "s"),
            identity: CorpusFixtures.identity
        )
        let data = try CorpusCoding.json(draw)
        let text = String(bytes: data, encoding: .utf8) ?? ""
        #expect(text.contains("\"m\" : 1") || text.contains("\"m\": 1"))
        #expect(text.contains("\"repos_in_split\""))
        #expect(text.contains("\"prs_available_in_repo\""))
        #expect(try CorpusCoding.decode(DrawDocument.self, from: data) == draw)
    }

    @Test("Days parse strictly, print as YYYY-MM-DD and add across months and leap years")
    func days() throws {
        let day = try #require(CorpusDay("2024-02-28"))
        #expect(day.adding(days: 1).description == "2024-02-29")
        #expect(day.adding(days: 2).description == "2024-03-01")
        #expect(CorpusDay("1970-01-01")?.daysSinceEpoch == 0)
        #expect(CorpusDay("2026-12-01")?.adding(days: -730).description == "2024-12-01")
        #expect(CorpusDay("2023-02-29") == nil)
        #expect(CorpusDay("2023-2-01") == nil)
        #expect(CorpusDay("2023-02-01T00:00:00Z") == nil)
    }

    @Test("A timestamp's day is its UTC calendar day")
    func timestamps() {
        #expect(CorpusDay.ofTimestamp("2025-03-14T23:59:59Z")?.description == "2025-03-14")
        #expect(CorpusDay.ofTimestamp("2025-03-14T23:30:00-02:00")?.description == "2025-03-15")
        #expect(CorpusDay.ofTimestamp("2025-03-14T00:00:00.250Z")?.description == "2025-03-14")
        #expect(CorpusDay.ofTimestamp("yesterday") == nil)
    }

    @Test("The window includes both ends")
    func window() throws {
        let window = CorpusWindow(asOf: try #require(CorpusDay("2026-12-01")), days: 730)
        #expect(window.contains(window.start))
        #expect(window.contains(window.end))
        #expect(!window.contains(window.start.adding(days: -1)))
        #expect(!window.contains(window.end.adding(days: 1)))
    }
}
