import Foundation
import TDReviewCore
import Testing

/// ID-6 (E64): `td-review classify --format json` shows every match's `method`, `score` and
/// `threshold`; New and Dropped rows have no match.
@Suite("ID-6: the classify JSON shows each match's method, score and threshold")
struct ClassificationMatchJSONTests {
    private static func row(_ name: String, _ changeClass: ChangeClass, match: TestMatch?) -> ClassifiedRow {
        let key = TestKey(module: "LibTests", suitePath: ["S"], name: name)
        return ClassifiedRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: changeClass == .dropped ? nil : key,
            changeClass: changeClass,
            framework: "swift-testing",
            file: "Tests/LibTests/S.swift",
            match: match
        )
    }

    private static let result = ClassificationResult(
        rows: [
            row("kept()", .unchanged, match: TestMatch(method: .key, score: 1, threshold: 1)),
            row("renamed()", .modifiedAssertive, match: TestMatch(method: .identicalBody, score: 1, threshold: 1)),
            row("added()", .new, match: nil),
            row("gone()", .dropped, match: nil),
        ],
        changedPaths: [],
        disclosures: [],
        warnings: []
    )

    @Test("Every matched row's JSON has match.method, match.score and match.threshold; New and Dropped none")
    func jsonMatch() throws {
        let header = ClassificationHeader(
            base: "a", baseSelection: "merge-base", head: "b", headSelection: "HEAD", packagePath: ".",
            toolVersion: "0.1.0-dev"
        )
        let data = try ClassificationRenderer.json(result: Self.result, header: header)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let body = try #require(object["result"] as? [String: Any])
        let rows = try #require(body["rows"] as? [[String: Any]])
        #expect(rows.count == 4)
        var methods: [String] = []
        for row in rows {
            let unmatched = ["new", "dropped"].contains(row["class"] as? String ?? "")
            let match = row["match"] as? [String: Any]
            #expect((match == nil) == unmatched)
            if let match {
                #expect(match.keys.sorted() == ["method", "score", "threshold"])
                #expect(match["score"] as? Double == 1 && match["threshold"] as? Double == 1)
                methods.append(match["method"] as? String ?? "")
            }
        }
        #expect(methods.sorted() == ["identical-body", "key"])
    }
}
