import Foundation
import TDReviewCore
import Testing

@Suite("Changed paths, revision selection and git errors (IN-1, IN-6)")
struct ChangedPathDiffTests {
    // MARK: - changed paths

    @Test("ChangedPathDiff reports added, deleted and modified paths by blob SHA, sorted")
    func changedPathDiff() {
        let base = ["Pkg/a": "1", "Pkg/b": "2", "Pkg/c": "3", "Elsewhere/x": "9"]
        let head = ["Pkg/a": "1", "Pkg/b": "20", "Pkg/d": "4", "Elsewhere/x": "10", "Elsewhere/y": "11"]

        let changes = ChangedPathDiff.changes(base: base, head: head, packagePrefix: "Pkg")
        #expect(changes.map(\.path) == ["b", "c", "d"])
        #expect(changes.map(\.change) == [.modified, .deleted, .added])

        let whole = ChangedPathDiff.changes(base: base, head: head, packagePrefix: "")
        #expect(whole.map { "\($0.change.rawValue) \($0.path)" } == [
            "modified Elsewhere/x", "added Elsewhere/y", "modified Pkg/b", "deleted Pkg/c", "added Pkg/d",
        ])
        #expect(ChangedPathDiff.changes(base: base, head: base, packagePrefix: "").isEmpty)
        #expect(ChangedPathDiff.changes(base: base, head: head, packagePrefix: "./Pkg/").map(\.path) == ["b", "c", "d"])
    }

    @Test("A prefix matches whole directory names only")
    func prefixBoundaries() {
        #expect(ChangedPathDiff.packageRelativePath("Pkg/a.swift", prefix: "Pkg") == "a.swift")
        #expect(ChangedPathDiff.packageRelativePath("PkgOther/a.swift", prefix: "Pkg") == nil)
        #expect(ChangedPathDiff.packageRelativePath("Pkg", prefix: "Pkg") == nil)
        #expect(ChangedPathDiff.packageRelativePath("a/b.swift", prefix: "") == "a/b.swift")
        #expect(ChangedPathDiff.normalisedPrefix("./A//B/") == "A/B")
        #expect(ChangedPathDiff.normalisedPrefix(".").isEmpty)
        #expect(ChangedPathDiff.normalisedPrefix("").isEmpty)
    }

    @Test("ChangedPathDiff over two real commits")
    func changedPathDiffFromCommits() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Sources/Lib/Lib.swift", "let a = 1")
        try fixture.write("Pkg/Tests/LibTests/LibTests.swift", "// tests")
        try fixture.write("Pkg/README.md", "readme")
        try fixture.write("Other/file.txt", "other")
        let base = try fixture.commit("base")
        try fixture.write("Pkg/Sources/Lib/Lib.swift", "let a = 2")
        try fixture.delete("Pkg/README.md")
        try fixture.write("Pkg/Tests/LibTests/New.swift", "// new")
        try fixture.write("Other/file.txt", "changed outside the package")
        let head = try fixture.commit("head")
        let repository = fixture.repository

        let changes = ChangedPathDiff.changes(
            base: try repository.blobs(at: base, under: "Pkg"),
            head: try repository.blobs(at: head, under: "Pkg"),
            packagePrefix: "Pkg"
        )
        #expect(changes.map { "\($0.change.rawValue) \($0.path)" } == [
            "deleted README.md", "modified Sources/Lib/Lib.swift", "added Tests/LibTests/New.swift",
        ])
    }

    // MARK: - revision selection

    @Test("IN-1: head defaults to HEAD and base to the merge-base with the default branch")
    func revisionDefaults() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        let fork = try fixture.commit("fork")
        try fixture.git("checkout", "--quiet", "-b", "feature")
        try fixture.write("b.txt", "b")
        let feature = try fixture.commit("feature")
        try fixture.git("checkout", "--quiet", "main")
        try fixture.write("c.txt", "c")
        try fixture.commit("main moves on")
        try fixture.git("checkout", "--quiet", "feature")

        let selection = try RevisionSelection.resolve(in: fixture.repository, base: nil, head: nil)
        #expect(selection == RevisionSelection(
            base: fork,
            baseSelection: "merge-base of HEAD and main",
            head: feature,
            headSelection: "HEAD"
        ))
    }

    @Test("Given revisions are resolved and labelled as given")
    func revisionGiven() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        let first = try fixture.commit("first")
        try fixture.write("a.txt", "b")
        let second = try fixture.commit("second")
        let repository = fixture.repository

        let given = try RevisionSelection.resolve(in: repository, base: "HEAD~1", head: "main")
        #expect(given == RevisionSelection(
            base: first,
            baseSelection: "given: HEAD~1",
            head: second,
            headSelection: "given: main"
        ))
        let headOnly = try RevisionSelection.resolve(in: repository, base: nil, head: "HEAD~1")
        #expect(headOnly.baseSelection == "merge-base of HEAD~1 and main")
        #expect(headOnly.base == first)
        let badBase = #expect(throws: InvalidRevisionError.self) {
            try RevisionSelection.resolve(in: repository, base: "nope", head: nil)
        }
        #expect(badBase?.option == "--base")
        #expect(badBase?.value == "nope")
        #expect(badBase?.description.hasPrefix("--base 'nope' does not name a commit\n") == true)
        let badHead = #expect(throws: InvalidRevisionError.self) {
            try RevisionSelection.resolve(in: repository, base: "HEAD", head: "nope")
        }
        #expect(badHead?.option == "--head")
    }

    @Test("GitError describes the command, exit status and stderr")
    func gitErrorDescription() {
        let error = GitError(command: ["-C", "/r", "rev-parse", "x"], exitStatus: 128, stderr: "fatal: bad\n")
        #expect(error.description == "git -C /r rev-parse x failed (exit 128): fatal: bad")
        #expect(GitError(command: ["status"], exitStatus: 1, stderr: "").description == "git status failed (exit 1)")
    }

    @Test("GitError for output git printed but TD-Review could not read claims no exit status (finding 18)")
    func gitErrorUnreadableOutput() {
        let error = GitError(
            command: ["-C", "/r", "ls-tree", "-r", "-z", "--full-tree", "abc", "--"],
            exitStatus: 0,
            stderr: "git printed text that is not valid UTF-8"
        )
        #expect(
            error.description == "git -C /r ls-tree -r -z --full-tree abc --: git printed text that is not valid UTF-8"
        )
        let unreadable = GitError(command: ["status"], exitStatus: 0, stderr: "")
        #expect(unreadable.description == "git status: output could not be read")
    }
}
