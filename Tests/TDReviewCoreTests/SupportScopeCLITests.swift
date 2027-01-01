import Foundation
import TDReviewCore
import Testing

/// CL-2: `--support-scope` on `classify` and `pr`, through the built binary (E79).
@Suite("td-review --support-scope: target by default, callgraph narrowed (CL-2, SW-14)")
struct SupportScopeCLITests {
    @Test("classify --support-scope callgraph is accepted, shows the narrowed line and narrows the rows")
    func classifyCallgraph() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", """
            // swift-tools-version:6.0
            import PackageDescription
            let package = Package(name: "P", targets: [.target(name: "Lib"), .testTarget(name: "LibTests")])
            """)
        try fixture.write("Sources/Lib/Lib.swift", "public func one() -> Int { 1 }\n")
        try fixture.write("Tests/LibTests/T.swift", """
            import Testing
            @Test func usesHelper() { #expect(helper() == 1) }
            @Test func other() { #expect(Bool(true)) }
            """)
        try fixture.write("Tests/LibTests/Helpers.swift", "func helper() -> Int { 1 }\n")
        let base = try fixture.commit("base")
        try fixture.write("Tests/LibTests/Helpers.swift", "func helper() -> Int { 2 }\n")
        try fixture.commit("head")

        let common = ["classify", "--package-path", fixture.root.path, "--base", base, "--head", "HEAD"]
        let wide = try CLIRun.tdReview(common + ["--format", "json"])
        #expect(wide.status == ExitStatus.completed.rawValue)
        #expect(wide.stdout.contains(ClassificationDisclosures.supportScope))

        let text = try CLIRun.tdReview(common + ["--support-scope", "callgraph", "--all"])
        #expect(text.status == ExitStatus.completed.rawValue)
        #expect(text.stdout.contains(ClassificationDisclosures.supportScopeNarrowed))
        #expect(text.stdout.contains("narrowed"))

        let json = try CLIRun.tdReview(common + ["--support-scope", "callgraph", "--format", "json"])
        let document = try #require(
            try JSONSerialization.jsonObject(with: Data(json.stdout.utf8)) as? [String: Any]
        )
        let result = try #require(document["result"] as? [String: Any])
        let rows = try #require(result["rows"] as? [[String: Any]])
        let classes = Dictionary(uniqueKeysWithValues: rows.compactMap { row -> (String, String)? in
            guard let key = row["key"] as? [String: Any], let name = key["name"] as? String,
                  let changeClass = row["class"] as? String else { return nil }
            return (name, changeClass)
        })
        #expect(classes["usesHelper()"] == "support-affected")
        #expect(classes["other()"] == "unchanged")
    }

    @Test("An unknown scope is a usage error on classify and pr", arguments: ["classify", "pr"])
    func unknownScope(command: String) throws {
        let run = try CLIRun.tdReview([command, "--support-scope", "everything"])
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stdout.isEmpty)
    }

    @Test("Both commands document the option", arguments: ["classify", "pr"])
    func help(command: String) throws {
        let run = try CLIRun.tdReview([command, "--help"])
        #expect(run.status == 0)
        #expect(run.stdout.contains("--support-scope"))
        #expect(run.stdout.contains("callgraph"))
    }
}
