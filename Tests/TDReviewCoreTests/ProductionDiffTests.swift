@testable import TDReviewCore
import Testing

/// E47, E129, E131: which changed files leave a pull request test-only.
@Suite("E131: documents at the package root are no production change")
struct ProductionDiffTests {
    private static let test = ChangedPath(
        path: "Tests/LibTests/T.swift", change: .modified, pathClass: .test, module: "LibTests"
    )

    private static func other(_ path: String, _ change: ChangedPath.Change = .modified) -> ChangedPath {
        ChangedPath(path: path, change: change, pathClass: .other, module: nil)
    }

    @Test("A README, CHANGELOG or LICENSE isn't counted, and the note says which", arguments: [
        ("README.md", "README"), ("README", "README"), ("Readme.zh-CN.md", "README"), ("CHANGELOG.md", "CHANGELOG"),
        ("changelog.txt", "CHANGELOG"), ("LICENSE", "LICENSE"), ("LICENSE.txt", "LICENSE"),
    ])
    func documents(_ path: String, name: String) {
        for change in [ChangedPath.Change.added, .modified, .deleted] {
            let diff = ProductionDiff([Self.test, Self.other(path, change)])
            #expect(diff.testOnly)
            #expect(diff.uncountedNote == "a change to \(name) isn't counted")
        }
    }

    @Test("Any other file that TD-Review can't place is", arguments: [
        "docs/README.md", "docs/rules.md", "README.swift", "READMEs.md", "LICENSE-3RD.txt", ".readme", "Makefile",
        "README.assets/logo.svg", "LICENSE.d/MIT.txt",
    ])
    func others(_ path: String) {
        let diff = ProductionDiff([Self.test, Self.other(path)])
        #expect(!diff.testOnly)
        #expect(diff.uncountedNote == nil)
    }

    @Test("A document that a target holds is part of the code")
    func inTarget() {
        let held = ChangedPath(path: "README.md", change: .modified, pathClass: .production, module: "Lib")
        #expect(!ProductionDiff([Self.test, held]).testOnly)
    }

    @Test("A document alone, or beside code, is no test-only pull request")
    func withoutTests() {
        let source = ChangedPath(path: "Sources/Lib/A.swift", change: .modified, pathClass: .production, module: "Lib")
        #expect(!ProductionDiff([Self.other("README.md")]).testOnly)
        #expect(!ProductionDiff([Self.other("README.md"), source], sameCode: [source.path]).testOnly)
        #expect(!ProductionDiff([Self.test, Self.other("README.md"), source]).testOnly)
    }

    @Test("The note has every reason, names each kind once, and holds no text of the repository's")
    func note() {
        let source = ChangedPath(path: "Sources/Lib/A.swift", change: .modified, pathClass: .production, module: "Lib")
        let paths = [Self.test, Self.other("CHANGELOG.md"), Self.other("README.md"), Self.other("README.de.md"), source]
        #expect(ProductionDiff(paths, sameCode: [source.path]).uncountedNote
            == "only comments or spacing change in 1 production file; "
            + "a change to README and CHANGELOG isn't counted")
        let hostile = ProductionDiff([Self.test, Self.other("README. @someone, see www.example.com\n.md")])
        #expect(hostile.uncountedNote == "a change to README isn't counted")
    }
}
