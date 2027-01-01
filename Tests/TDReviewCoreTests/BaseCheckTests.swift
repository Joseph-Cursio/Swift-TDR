import Foundation
@testable import TDReviewCore
import Testing

@Suite("E134: a base that isn't where the branch started, and no base at all")
struct BaseCheckTests {
    /// `feature` has one commit and left main at `start`; main has `ahead` later ones. `feature` is checked out.
    private struct Branches {
        let fixture: GitFixture
        let start: String
        var repository: GitRepository { fixture.repository }

        init(ahead: Int = 1) throws {
            fixture = try GitFixture()
            try fixture.write("a.txt", "a")
            start = try fixture.commit("start")
            try fixture.git("branch", "feature")
            for index in 0..<ahead {
                try fixture.write("main\(index).txt", "main")
                try fixture.commit("main \(index)")
            }
            try fixture.git("checkout", "--quiet", "feature")
            try fixture.write("b.txt", "b")
            try fixture.commit("feature")
        }

        func warnings(base: String?, head: String? = nil) throws -> [String] {
            try RevisionSelection.resolve(in: repository, base: base, head: head).baseWarnings
        }

        /// A remote branch, as a fetch leaves it.
        func remote(_ name: String, at revision: String) throws {
            try fixture.git("update-ref", "refs/remotes/\(name)", revision)
        }
    }

    @Test("A given base with commits that the head lacks: how many, and what to do")
    func givenBaseIsAhead() throws {
        let one = try Branches()
        defer { one.fixture.remove() }
        #expect(try one.warnings(base: "main") == [
            "`main` has 1 commit that `HEAD` doesn't have, and what changed there is shown here as if this branch had "
                + "undone it. Leave out `--base` to compare with the commit where this branch left `main`",
        ])
        #expect(try RevisionSelection.resolve(in: one.repository, base: "main", head: nil).baseSelection
            == "given: main")
        let two = try Branches(ahead: 2)
        defer { two.fixture.remove() }
        let warning = try #require(try two.warnings(base: "main", head: "feature").first)
        #expect(warning.hasPrefix("`main` has 2 commits that `feature` doesn't have"))
    }

    @Test("A release branch that left main before this one did: main's commits in between aren't the branch's")
    func releaseBranch() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        func commit(_ name: String) throws -> String {
            try fixture.write("\(name).txt", name)
            return try fixture.commit(name)
        }
        _ = try commit("start")
        try fixture.git("checkout", "--quiet", "-b", "release")
        _ = try commit("hotfix")
        try fixture.git("checkout", "--quiet", "main")
        let left = try commit("colleague")
        try fixture.git("checkout", "--quiet", "-b", "topic")
        _ = try commit("mine")
        let warning = try #require(
            try RevisionSelection.resolve(in: fixture.repository, base: "release", head: nil).baseWarnings.first
        )
        #expect(warning.hasSuffix("Leave out `--base` to compare with the commit where this branch left `main`"))
        #expect(try RevisionSelection.resolve(in: fixture.repository, base: nil, head: nil).base == left)

        // Without a main that both know, the last commit in common is all there is to name.
        try fixture.git("branch", "--move", "main", "trunk")
        let other = try #require(
            try RevisionSelection.resolve(in: fixture.repository, base: "release", head: nil).baseWarnings.first
        )
        #expect(other.hasSuffix("to compare with the last commit that both have"))
    }

    @Test("A branch whose text is in main already, as after a squash merge, undoes nothing")
    func squashMerged() throws {
        let branches = try Branches(ahead: 0)
        defer { branches.fixture.remove() }
        let fixture = branches.fixture
        try fixture.git("checkout", "--quiet", "main")
        try fixture.write("b.txt", "b")
        try fixture.commit("feature, squashed")
        try fixture.git("checkout", "--quiet", "feature")
        try fixture.write("c.txt", "c")
        try fixture.commit("more")
        #expect(try branches.warnings(base: "main").isEmpty)
        try fixture.write("b.txt", "changed")
        try fixture.commit("more on the same file")
        #expect(try branches.warnings(base: "main").count == 1)
    }

    @Test("No warning when the head has everything the base has, or when base and head are the same")
    func givenBaseIsFine() throws {
        let branches = try Branches()
        defer { branches.fixture.remove() }
        #expect(try branches.warnings(base: "HEAD~1").isEmpty)
        #expect(try branches.warnings(base: "HEAD").isEmpty)
        #expect(try branches.warnings(base: nil).isEmpty)
        try branches.fixture.git("merge", "--quiet", "--no-edit", "main")
        #expect(try branches.warnings(base: "main").isEmpty)
    }

    @Test("A base that is newer than the head: swapped")
    func swapped() throws {
        let branches = try Branches()
        defer { branches.fixture.remove() }
        #expect(try branches.warnings(base: "main", head: "main~1") == [
            "`main` has everything that `main~1` has, and 1 commit more, shown here as if undone. "
                + "To compare the other way round, swap `--base` and `--head`",
        ])
    }

    @Test("Histories without a common commit: a warning for a given base, an error for the default one")
    func unrelated() throws {
        let branches = try Branches()
        defer { branches.fixture.remove() }
        try branches.fixture.git("checkout", "--quiet", "--orphan", "island")
        try branches.fixture.commit("island")
        let warning = try #require(try branches.warnings(base: "main").first)
        #expect(warning.hasPrefix("`main` and `HEAD` have no commit in common here"))
        #expect(!warning.contains("unshallow"))
        let error = #expect(throws: MissingBaseError.self) { try branches.warnings(base: nil) }
        #expect(error?.description.contains("Pass `--base <branch>`") == true)
    }

    @Test("A copy with only the newest commit: the advised fetch puts it right")
    func shallowCopy() throws {
        let source = try Branches()
        defer { source.fixture.remove() }
        // A server's HEAD is its main, so the copy gets no default branch.
        try source.fixture.git("checkout", "--quiet", "main")
        let copy = try GitFixture()
        defer { copy.remove() }
        try copy.git("remote", "add", "-t", "feature", "origin", "file://\(source.fixture.resolvedRoot)")
        try copy.git("fetch", "--quiet", "--depth", "1", "origin", "feature")
        try copy.git("checkout", "--quiet", "-b", "feature", "FETCH_HEAD")
        let resolve = { (base: String?) in
            try RevisionSelection.resolve(in: copy.repository, base: base, head: nil)
        }
        let noDefault = #expect(throws: MissingBaseError.self) { try resolve(nil) }
        let advice = "`git fetch --unshallow origin '+refs/heads/*:refs/remotes/origin/*'` "
            + "(in GitHub's checkout action: `fetch-depth: 0`)"
        #expect(noDefault?.description.contains(advice + ". If the main branch isn't `origin/main`") == true)

        try copy.git("fetch", "--quiet", "--depth", "1", "origin", "main:refs/remotes/origin/main")
        let noStart = #expect(throws: MissingBaseError.self) { try resolve(nil) }
        #expect(noStart?.description.hasSuffix(advice) == true)
        #expect(try resolve("origin/main").baseWarnings.first?.hasSuffix(advice) == true)

        try copy.git("fetch", "--quiet", "--unshallow", "origin", "+refs/heads/*:refs/remotes/origin/*")
        #expect(try resolve(nil).base == source.start)
        try copy.git("remote", "rename", "origin", "server")
        #expect(copy.repository.onlyRemote() == "server")
    }

    @Test("A stale default branch: upstream's main, or the branch this one was made from, knows better")
    func staleDefault() throws {
        // origin/main is one commit old; the branch was made from the project's main.
        let branches = try Branches(ahead: 1)
        defer { branches.fixture.remove() }
        let fixture = branches.fixture
        try branches.remote("origin/main", at: branches.start)
        try fixture.git("checkout", "--quiet", "-B", "feature", "main")
        try fixture.write("c.txt", "c")
        try fixture.commit("mine")
        let newer = try fixture.git("rev-parse", "main")
        try fixture.git("branch", "--quiet", "--force", "main", branches.start)
        #expect(try branches.warnings(base: nil).isEmpty)

        let expected = "1 commit of `upstream/main` that `main` doesn't have can be shown here as this branch's work. "
            + "Pass `--base \(newer.prefix(12))` to compare with the commit where this branch left `upstream/main`"
        try branches.remote("upstream/main", at: newer)
        #expect(try branches.warnings(base: nil) == [expected])
        #expect(try branches.warnings(base: nil, head: "feature") == [expected])
        #expect(try branches.warnings(base: String(newer.prefix(12))).isEmpty)
        // The same for a main that is named, and not for an old commit.
        #expect(try branches.warnings(base: "main") == [expected])
        #expect(try branches.warnings(base: branches.start).isEmpty)

        // The same under a name of its own, which only the branch's settings tell.
        try branches.remote("ledger/main", at: newer)
        try fixture.git("update-ref", "-d", "refs/remotes/upstream/main")
        #expect(try branches.warnings(base: nil).isEmpty)
        try follow("ledger", "main", in: fixture)
        #expect(try branches.warnings(base: nil).first?.contains("of `ledger/main` that `main`") == true)
    }

    @Test("Of several newer ones the newest counts, and a local branch of a remote one's name doesn't hide it")
    func newestOfSeveral() throws {
        let branches = try Branches(ahead: 2)
        defer { branches.fixture.remove() }
        let fixture = branches.fixture
        try branches.remote("upstream/main", at: "main~1")
        try branches.remote("ledger/main", at: "main")
        try fixture.git("checkout", "--quiet", "-B", "feature", "main")
        try fixture.write("c.txt", "c")
        try fixture.commit("mine")
        try fixture.git("branch", "--force", "main", branches.start)
        try fixture.git("branch", "upstream/main", branches.start)
        #expect(try branches.warnings(base: nil).first?.hasPrefix("1 commit of `upstream/main`") == true)
        try follow("ledger", "main", in: fixture)
        #expect(try branches.warnings(base: nil).first?.hasPrefix("2 commits of `ledger/main`") == true)
    }

    @Test("A branch name can't end its code in the comment, or change what a terminal shows")
    func oddName() throws {
        let branches = try Branches()
        defer { branches.fixture.remove() }
        let name = "f`@octocat`y\u{202E}x"
        try branches.fixture.git("branch", name)
        let warning = try #require(try branches.warnings(base: "main", head: name).first)
        #expect(warning.contains("that `f?@octocat?y?x` doesn't have"))
        #expect(MarkdownText.ruleText(warning).contains("`f?@octocat?y?x`"))
    }

    @Test("The branch it is pushed to, and a project's main that has the whole branch, give no warning")
    func pushedBranch() throws {
        let branches = try Branches()
        defer { branches.fixture.remove() }
        try branches.fixture.write("c.txt", "c")
        try branches.fixture.commit("not pushed yet")
        try branches.remote("fork/feature", at: "HEAD~1")
        try follow("fork", "feature", in: branches.fixture)
        #expect(try branches.warnings(base: nil).isEmpty)
        try branches.remote("upstream/main", at: "HEAD")
        #expect(try branches.warnings(base: nil).isEmpty)
    }

    /// `git branch --set-upstream-to`, without a real remote.
    private func follow(_ remote: String, _ branch: String, in fixture: GitFixture) throws {
        try fixture.git("config", "remote.\(remote).url", "https://git.example.invalid/\(remote).git")
        try fixture.git("config", "remote.\(remote).fetch", "+refs/heads/*:refs/remotes/\(remote)/*")
        try fixture.git("config", "branch.feature.remote", remote)
        try fixture.git("config", "branch.feature.merge", "refs/heads/\(branch)")
    }
}
