import Foundation
import TDReviewCore
import Testing

@Suite("Read-only git access (IN-1, IN-3, NFR-4)")
struct GitRepositoryTests {
    // MARK: - discover

    @Test("discover finds the top level from the root and from a subdirectory")
    func discover() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Sub/file.txt", "x")
        try fixture.commit("init")

        #expect(try GitRepository.discover(containing: fixture.root.path).root == fixture.resolvedRoot)
        let nested = fixture.root.appendingPathComponent("Pkg/Sub").path
        #expect(try GitRepository.discover(containing: nested).root == fixture.resolvedRoot)
    }

    @Test("discover outside a repository, or of a missing path, throws GitError")
    func discoverOutside() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-not-a-repo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        // The temporary directory could itself sit inside a repository; only then would discovery succeed.
        let parent = directory.deletingLastPathComponent().path
        let parentIsInRepository = (try? GitRepository.discover(containing: parent)) != nil
        if !parentIsInRepository {
            #expect(throws: GitError.self) { try GitRepository.discover(containing: directory.path) }
        }
        let error = #expect(throws: GitError.self) {
            try GitRepository.discover(containing: directory.appendingPathComponent("missing").path)
        }
        #expect(error?.exitStatus != 0)
        #expect(error?.command.contains("--show-toplevel") == true)
    }

    @Test("relativePrefix is the package directory relative to the root, empty at the root")
    func relativePrefix() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Packages/Core/Package.swift", "// manifest")
        try fixture.commit("init")

        let repository = try GitRepository.discover(containing: fixture.root.path)
        #expect(try repository.relativePrefix(of: fixture.root.path).isEmpty)
        let package = fixture.root.appendingPathComponent("Packages/Core").path
        #expect(try repository.relativePrefix(of: package) == "Packages/Core")
    }

    @Test("relativePrefix keeps a package directory's leading and trailing spaces (finding 16)")
    func relativePrefixWithSpaces() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write(" Lead/Package.swift", "// the real package")
        try fixture.write("Lead/Package.swift", "// a decoy beside it")
        try fixture.write("Trail /Package.swift", "// trailing space")
        try fixture.commit("init")

        let repository = try GitRepository.discover(containing: fixture.root.path)
        #expect(try repository.relativePrefix(of: fixture.root.appendingPathComponent(" Lead").path) == " Lead")
        #expect(try repository.relativePrefix(of: fixture.root.appendingPathComponent("Trail ").path) == "Trail ")
    }

    @Test("discover keeps a repository root whose name ends in a space (finding 16)")
    func discoverRootWithTrailingSpace() throws {
        let fixture = try GitFixture(directorySuffix: " ")
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("init")

        let repository = try GitRepository.discover(containing: fixture.root.path)
        #expect(repository.root == fixture.resolvedRoot)
        #expect(repository.root.hasSuffix(" "))
        #expect(try repository.dirtyTrackedPaths().isEmpty)
    }

    // MARK: - resolveCommit

    @Test("resolveCommit gives the full SHA for HEAD, a branch and an abbreviated SHA")
    func resolveCommit() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        let sha = try fixture.commit("first")
        let repository = fixture.repository

        #expect(try repository.resolveCommit("HEAD") == sha)
        #expect(try repository.resolveCommit("main") == sha)
        #expect(try repository.resolveCommit(String(sha.prefix(10))) == sha)
        #expect(sha.count == 40)
    }

    @Test("resolveCommit of an invalid or option-like revision throws GitError", arguments: [
        "no-such-branch", "--all", "HEAD~5", "",
    ])
    func resolveInvalid(rev: String) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("first")

        let error = #expect(throws: GitError.self) { try fixture.repository.resolveCommit(rev) }
        #expect(error?.exitStatus != 0)
        #expect(error?.command.contains("rev-parse") == true)
        #expect(error?.description.hasPrefix("git -C ") == true)
    }

    @Test("resolveCommit of a tree object throws: only commits are accepted")
    func resolveTree() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("first")
        let tree = try fixture.git("rev-parse", "HEAD^{tree}")
        #expect(throws: GitError.self) { try fixture.repository.resolveCommit(tree) }
    }

    // MARK: - defaultBranch

    @Test("defaultBranch is main or master when origin/HEAD is not set", arguments: ["main", "master"])
    func defaultBranchLocal(branch: String) throws {
        let fixture = try GitFixture(initialBranch: branch)
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("first")
        try fixture.git("checkout", "--quiet", "-b", "feature")

        #expect(try fixture.repository.defaultBranch() == branch)
    }

    @Test("defaultBranch prefers main over master")
    func defaultBranchPrefersMain() throws {
        let fixture = try GitFixture(initialBranch: "master")
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("first")
        try fixture.git("branch", "main")

        #expect(try fixture.repository.defaultBranch() == "main")
    }

    @Test("defaultBranch follows refs/remotes/origin/HEAD when it is set and resolves")
    func defaultBranchOriginHead() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        let sha = try fixture.commit("first")
        try fixture.git("update-ref", "refs/remotes/origin/develop", sha)
        try fixture.git("symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/develop")

        #expect(try fixture.repository.defaultBranch() == "origin/develop")
    }

    @Test("A dangling origin/HEAD falls back to main")
    func defaultBranchDanglingOriginHead() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("first")
        try fixture.git("symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/gone")

        #expect(try fixture.repository.defaultBranch() == "main")
    }

    @Test("defaultBranch throws when there is no origin/HEAD, main or master")
    func defaultBranchNone() throws {
        let fixture = try GitFixture(initialBranch: "trunk")
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("first")

        let error = #expect(throws: GitError.self) { try fixture.repository.defaultBranch() }
        #expect(error?.stderr.contains("no default branch") == true)
    }

    // MARK: - mergeBase

    @Test("mergeBase is the fork point of a branch from an advanced main (IN-1)")
    func mergeBase() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        let fork = try fixture.commit("fork point")
        try fixture.git("checkout", "--quiet", "-b", "feature")
        try fixture.write("b.txt", "b")
        let feature = try fixture.commit("feature work")
        try fixture.git("checkout", "--quiet", "main")
        try fixture.write("c.txt", "c")
        let advanced = try fixture.commit("main moves on")
        let repository = fixture.repository

        #expect(try repository.mergeBase("feature", "main") == fork)
        #expect(try repository.mergeBase(feature, advanced) == fork)
        #expect(try repository.mergeBase("main", "main") == advanced)
        #expect(throws: GitError.self) { try repository.mergeBase("feature", "nope") }
    }

    @Test("mergeBase of unrelated histories throws GitError")
    func mergeBaseUnrelated() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("first")
        try fixture.git("checkout", "--quiet", "--orphan", "island")
        try fixture.write("z.txt", "z")
        try fixture.commit("unrelated")

        #expect(throws: GitError.self) { try fixture.repository.mergeBase("island", "main") }
    }
}
