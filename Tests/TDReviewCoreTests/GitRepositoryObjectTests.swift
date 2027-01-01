import Foundation
import TDReviewCore
import Testing

/// Symbolic links (D20), paths that are not UTF-8 (D22) and refused revisions.
@Suite("Read-only git access: links, odd paths and refused revisions (D20, D22)")
struct GitTreeListingTests {
    // MARK: - D20: symbolic links

    @Test("D20: links resolve within the tree to their target's blob, under the link's path")
    func symlinksResolve() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Shared/SharedTests.swift", "@Test func shared() {}")
        try fixture.write("Pkg/Tests/FooTests/Own.swift", "own")
        try fixture.symlink("Pkg/Tests/FooTests/SharedTests.swift", to: "../../../Shared/SharedTests.swift")
        try fixture.symlink("Pkg/Chain.swift", to: "Tests/FooTests/SharedTests.swift")
        try fixture.symlink("Pkg/SharedDir", to: "../Shared")
        try fixture.symlink("Pkg/ViaDirectory.swift", to: "SharedDir/./SharedTests.swift")
        let sha = try fixture.commit("links")
        let target = try fixture.git("rev-parse", "\(sha):Shared/SharedTests.swift")

        let listing = try fixture.repository.tree(at: sha, under: "Pkg")
        #expect(listing.blobs["Pkg/Tests/FooTests/SharedTests.swift"] == target)
        #expect(listing.blobs["Pkg/Chain.swift"] == target)
        #expect(listing.blobs["Pkg/ViaDirectory.swift"] == target)
        #expect(listing.blobs["Pkg/Tests/FooTests/Own.swift"] != nil)
        // D20 (revised): a link to a directory contributes its files under the link's path.
        #expect(listing.unresolvedSymlinks.isEmpty)
        #expect(listing.blobs["Pkg/SharedDir"] == nil)
        #expect(listing.blobs["Pkg/SharedDir/SharedTests.swift"] == target)
        #expect(listing.blobs["Shared/SharedTests.swift"] == nil)
        // A link to a file is an entry of its own, so only the directory link's file is listed as elsewhere.
        #expect(listing.linkedPaths == ["Pkg/SharedDir/SharedTests.swift": "Shared/SharedTests.swift"])
        #expect(try fixture.repository.blobs(at: sha, under: "Pkg") == listing.blobs)
    }

    @Test("D20: absolute, escaping, missing and looping links, and chains over 8 hops, are skipped and listed")
    func symlinksUnresolved() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("file.txt", "x")
        try fixture.symlink("absolute", to: "/etc/hosts")
        try fixture.symlink("escapes", to: "../outside.txt")
        try fixture.symlink("missing", to: "nope.txt")
        try fixture.symlink("loopA", to: "loopB")
        try fixture.symlink("loopB", to: "loopA")
        // hop0 → hop1 → … → hop8 → file.txt: hop1 needs 8 links, hop0 needs 9.
        for index in 0..<9 {
            try fixture.symlink("hop\(index)", to: index == 8 ? "file.txt" : "hop\(index + 1)")
        }
        let sha = try fixture.commit("links")
        let file = try fixture.git("rev-parse", "\(sha):file.txt")

        let listing = try fixture.repository.tree(at: sha, under: "")
        #expect(listing.blobs["hop1"] == file)
        #expect(listing.blobs["hop8"] == file)
        #expect(listing.blobs["hop0"] == nil)
        #expect(listing.unresolvedSymlinks == ["absolute", "escapes", "hop0", "loopA", "loopB", "missing"])
        #expect(listing.blobs.keys.sorted() == ["file.txt"] + (1...8).map { "hop\($0)" })
    }

    // MARK: - D22: paths that are not UTF-8

    @Test("D22: a path that is not UTF-8 is spelled with octal escapes instead of failing the read")
    func nonUTF8Path() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/a.txt", "a")
        try fixture.commit("init")
        try fixture.stageRawPath(Array("Pkg/docs-".utf8) + [0xFF, 0xFE] + Array(".txt".utf8), contents: "bytes")
        let sha = try fixture.commitIndex("add a byte-named file")

        let listing = try fixture.repository.tree(at: sha, under: "Pkg")
        let escaped = #"Pkg/docs-\377\376.txt"#
        #expect(listing.undecodablePaths == [escaped])
        #expect(listing.blobs.keys.sorted() == ["Pkg/a.txt", escaped])
        #expect(try fixture.repository.blobs(at: sha, under: "").count == 2)
    }

    @Test("N6, D22: non-UTF-8 paths differing only in invalid bytes, or in a literal backslash, never collide")
    func nonUTF8PathsStayApart() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("init")
        try fixture.stageRawPath(Array("f".utf8) + [0xFE] + Array(".json".utf8), contents: "one")
        try fixture.stageRawPath(Array("f".utf8) + [0xFF] + Array(".json".utf8), contents: "two")
        // `f\376` written literally, plus an invalid byte: escaping the backslash keeps it apart.
        try fixture.stageRawPath(Array(#"f\376"#.utf8) + [0xFF] + Array(".json".utf8), contents: "three")
        try fixture.stageRawPath(Array("f".utf8) + [0xFE, 0xFF] + Array(".json".utf8), contents: "four")
        let sha = try fixture.commitIndex("byte-named files")

        let listing = try fixture.repository.tree(at: sha, under: "")
        let expected = [#"f\376.json"#, #"f\376\377.json"#, #"f\377.json"#, #"f\\376\377.json"#]
        #expect(listing.undecodablePaths == expected)
        #expect(Set(listing.blobs.values).count == 5)
        #expect(listing.blobs.count == 5)
    }

    @Test("N7, D20: a directory link expands to every file under it, nested links included, cycles guarded")
    func directoryLinks() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Shared/A.swift", "a")
        try fixture.write("Shared/Deep/B.swift", "b")
        try fixture.write("Other/C.swift", "c")
        try fixture.symlink("Shared/Deep/ToOther", to: "../../Other")
        try fixture.symlink("Shared/Loop", to: ".")
        try fixture.symlink("Pkg/Tests/FooTests/Dir", to: "../../../Shared")
        let sha = try fixture.commit("links")
        func blob(_ path: String) throws -> String { try fixture.git("rev-parse", "\(sha):\(path)") }

        let listing = try fixture.repository.tree(at: sha, under: "Pkg")
        #expect(listing.unresolvedSymlinks.isEmpty)
        #expect(listing.blobs == [
            "Pkg/Tests/FooTests/Dir/A.swift": try blob("Shared/A.swift"),
            "Pkg/Tests/FooTests/Dir/Deep/B.swift": try blob("Shared/Deep/B.swift"),
            "Pkg/Tests/FooTests/Dir/Deep/ToOther/C.swift": try blob("Other/C.swift"),
        ])
        #expect(listing.linkedPaths == [
            "Pkg/Tests/FooTests/Dir/A.swift": "Shared/A.swift",
            "Pkg/Tests/FooTests/Dir/Deep/B.swift": "Shared/Deep/B.swift",
            "Pkg/Tests/FooTests/Dir/Deep/ToOther/C.swift": "Other/C.swift",
        ])
    }

    @Test("D20: a link to its own directory or an ancestor, the root included, is never expanded and is listed apart")
    func enclosingDirectoryLinks() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Tests/FooTests/FooTests.swift", "foo")
        try fixture.write("Shared/S.swift", "s")
        try fixture.symlink("Pkg/Tests/FooTests/Self", to: ".")
        try fixture.symlink("Pkg/Tests/FooTests/Up", to: "..")
        try fixture.symlink("Pkg/Tests/FooTests/Back", to: "../../Tests/FooTests")
        try fixture.symlink("Pkg/Root", to: "..")
        try fixture.symlink("Shared/loop", to: "..")
        try fixture.symlink("Top", to: ".")
        try fixture.symlink("Pkg/Tests/FooTests/Dir", to: "../../../Shared")
        let sha = try fixture.commit("links")
        func blob(_ path: String) throws -> String { try fixture.git("rev-parse", "\(sha):\(path)") }

        let listing = try fixture.repository.tree(at: sha, under: "Pkg")
        #expect(listing.unresolvedSymlinks.isEmpty)
        #expect(listing.enclosingSymlinks == [
            "Pkg/Root", "Pkg/Tests/FooTests/Back", "Pkg/Tests/FooTests/Self", "Pkg/Tests/FooTests/Up",
        ])
        // Each file once: no copy under Self, Up, Back or Root, nor under Dir/loop.
        #expect(listing.blobs == [
            "Pkg/Tests/FooTests/FooTests.swift": try blob("Pkg/Tests/FooTests/FooTests.swift"),
            "Pkg/Tests/FooTests/Dir/S.swift": try blob("Shared/S.swift"),
        ])

        let whole = try fixture.repository.tree(at: sha, under: "")
        #expect(whole.unresolvedSymlinks.isEmpty)
        #expect(whole.enclosingSymlinks == [
            "Pkg/Root", "Pkg/Tests/FooTests/Back", "Pkg/Tests/FooTests/Self", "Pkg/Tests/FooTests/Up",
            "Shared/loop", "Top",
        ])
        #expect(whole.blobs.keys.sorted() == [
            "Pkg/Tests/FooTests/Dir/S.swift", "Pkg/Tests/FooTests/FooTests.swift", "Shared/S.swift",
        ])
    }

    @Test("GitError for a refused revision carries the full argument list, including -C <root>")
    func refusedRevisionCommand() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("init")
        let error = #expect(throws: GitError.self) { try fixture.repository.blobs(at: "--output=x", under: "Pkg") }
        #expect(error?.command.prefix(3) == ["-C", fixture.resolvedRoot, "ls-tree"])
        #expect(error?.command.last == "Pkg")
        #expect(error?.description.contains("exit 0") == false)
    }
}

@Suite("Read-only git access: working tree, trees and blobs (IN-3, NFR-4)")
struct GitRepositoryObjectTests {
    // MARK: - dirtyTrackedPaths

    @Test("dirtyTrackedPaths lists modified and staged tracked files, never untracked ones (IN-3)")
    func dirtyTrackedPaths() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("tracked.txt", "one")
        try fixture.write("dir/other.txt", "two")
        try fixture.write("deleted.txt", "three")
        try fixture.commit("init")
        let repository = fixture.repository
        #expect(try repository.dirtyTrackedPaths().isEmpty)

        try fixture.write("untracked.txt", "new")
        #expect(try repository.dirtyTrackedPaths().isEmpty)

        try fixture.write("tracked.txt", "changed")
        try fixture.write("staged new.txt", "added")
        try fixture.git("add", "staged new.txt")
        try fixture.delete("deleted.txt")
        #expect(try repository.dirtyTrackedPaths() == ["deleted.txt", "staged new.txt", "tracked.txt"])
    }

    @Test("A staged rename reports both paths")
    func dirtyRename() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("old.txt", "contents long enough to be detected as a rename\n")
        try fixture.commit("init")
        try fixture.git("mv", "old.txt", "new.txt")

        #expect(try fixture.repository.dirtyTrackedPaths() == ["new.txt", "old.txt"])
    }

    @Test("NFR-4: reading never rewrites the index or changes the checkout")
    func readOnly() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/a.txt", "a")
        let sha = try fixture.commit("init")
        // Rewrite with the same contents so the index's stat data is stale: a plain
        // `git status` would refresh and rewrite the index.
        try fixture.write("Pkg/a.txt", "a")
        let indexURL = fixture.root.appendingPathComponent(".git/index")
        let indexBefore = try Data(contentsOf: indexURL)
        let headBefore = try fixture.git("rev-parse", "HEAD")

        let repository = fixture.repository
        _ = try repository.dirtyTrackedPaths()
        let blobs = try repository.blobs(at: sha, under: "Pkg")
        _ = try repository.contents(ofBlobs: Array(blobs.values))
        _ = try repository.defaultBranch()
        _ = try repository.mergeBase("HEAD", "main")

        #expect(try Data(contentsOf: indexURL) == indexBefore)
        #expect(try fixture.git("rev-parse", "HEAD") == headBefore)
        #expect(try String(contentsOf: fixture.root.appendingPathComponent("Pkg/a.txt"), encoding: .utf8) == "a")
    }

    // MARK: - blobs

    @Test("blobs lists files under the prefix, keyed by repository-relative path")
    func blobsUnderPrefix() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/a.swift", "a")
        try fixture.write("Pkg/Sub/b.swift", "b")
        try fixture.write("PkgOther/c.swift", "c")
        try fixture.write("root.txt", "r")
        let sha = try fixture.commit("init")
        let repository = fixture.repository

        let package = try repository.blobs(at: sha, under: "Pkg")
        #expect(package.keys.sorted() == ["Pkg/Sub/b.swift", "Pkg/a.swift"])
        #expect(package["Pkg/a.swift"] == (try fixture.git("rev-parse", "\(sha):Pkg/a.swift")))
        #expect(try repository.blobs(at: sha, under: "./Pkg/") == package)
        #expect(try repository.blobs(at: sha, under: "Pkg/Sub").keys.sorted() == ["Pkg/Sub/b.swift"])
        #expect(try repository.blobs(at: sha, under: "Missing").isEmpty)

        let whole = try repository.blobs(at: sha, under: "")
        #expect(whole.keys.sorted() == ["Pkg/Sub/b.swift", "Pkg/a.swift", "PkgOther/c.swift", "root.txt"])
    }

    @Test("blobs reads the committed tree, not the working tree")
    func blobsCommittedOnly() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        let first = try fixture.commit("first")
        try fixture.write("b.txt", "b")
        try fixture.write("a.txt", "edited")
        try fixture.commit("second")
        try fixture.write("uncommitted.txt", "u")

        let firstBlobs = try fixture.repository.blobs(at: first, under: "")
        #expect(firstBlobs.keys.sorted() == ["a.txt"])
        let head = try fixture.repository.blobs(at: try fixture.repository.resolveCommit("HEAD"), under: "")
        #expect(head.keys.sorted() == ["a.txt", "b.txt"])
        #expect(head["a.txt"] != firstBlobs["a.txt"])
    }

    @Test("blobs skips submodule commits and keeps paths with spaces and Unicode")
    func blobsSkipsSubmodules() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a b/naïve.txt", "x")
        let first = try fixture.commit("init")
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(first),vendor/sub")
        let sha = try fixture.commitIndex("add a gitlink")

        let blobs = try fixture.repository.blobs(at: sha, under: "")
        #expect(blobs.keys.sorted() == ["a b/naïve.txt"])
        // IN-2 (E68): the gitlink is listed apart, with the commit it records.
        #expect(try fixture.repository.tree(at: sha, under: "").gitlinks == ["vendor/sub": first])
        #expect(try fixture.repository.tree(at: sha, under: "vendor").gitlinks == ["vendor/sub": first])
        #expect(try fixture.repository.tree(at: sha, under: "a b").gitlinks.isEmpty)
    }

    @Test("blobs refuses a revision that starts with '-'")
    func blobsOptionLike() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.commit("init")
        #expect(throws: GitError.self) { try fixture.repository.blobs(at: "--output=x", under: "") }
    }

    // MARK: - contents

    @Test("contents returns exact bytes for text, binary and files over 1 MB")
    func contents() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let text = Data("line one\nline two\n".utf8)
        let binary = Data((0...255).map { UInt8($0) } + [0, 10, 0, 13, 10])
        var generator = SplitMix64(seed: 42)
        let large = Data((0..<1_500_000).map { _ in UInt8(truncatingIfNeeded: generator.next()) })
        let empty = Data()
        try fixture.write("text.txt", text)
        try fixture.write("binary.bin", binary)
        try fixture.write("large.bin", large)
        try fixture.write("empty.txt", empty)
        let sha = try fixture.commit("init")
        let repository = fixture.repository
        let blobs = try repository.blobs(at: sha, under: "")

        let shas = try ["text.txt", "binary.bin", "large.bin", "empty.txt"].map { try #require(blobs[$0]) }
        let contents = try repository.contents(ofBlobs: shas + [shas[0]])
        #expect(contents.count == 4)
        #expect(contents[shas[0]] == text)
        #expect(contents[shas[1]] == binary)
        #expect(contents[shas[2]] == large)
        #expect(contents[shas[3]] == empty)
    }

    @Test("contents of no SHAs is empty and runs nothing")
    func contentsEmpty() throws {
        let repository = GitRepository(root: "/nonexistent-td-review-path")
        #expect(try repository.contents(ofBlobs: []).isEmpty)
    }

    @Test("contents of a malformed, missing or non-blob object throws GitError")
    func contentsInvalid() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        let commit = try fixture.commit("init")
        let repository = fixture.repository

        #expect(throws: GitError.self) { try repository.contents(ofBlobs: ["zz"]) }
        #expect(throws: GitError.self) { try repository.contents(ofBlobs: [String(commit.prefix(12))]) }
        #expect(throws: GitError.self) { try repository.contents(ofBlobs: [String(repeating: "0", count: 40)]) }
        #expect(throws: GitError.self) { try repository.contents(ofBlobs: [commit]) }
    }

    // MARK: - Finding 21: submodules

    @Test("A submodule with only untracked content does not make the tree dirty (finding 21)")
    func dirtySubmoduleUntracked() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a")
        try fixture.write("vendor/sub/inner.txt", "inner")
        try fixture.git("-C", "vendor/sub", "init", "--quiet", "-b", "main")
        try fixture.git("-C", "vendor/sub", "add", "inner.txt")
        try fixture.git("-C", "vendor/sub", "commit", "--quiet", "-m", "inner")
        try fixture.commit("add a nested repository as a gitlink")
        #expect(try fixture.git("ls-files", "--stage", "vendor/sub").hasPrefix("160000"))
        #expect(try fixture.repository.dirtyTrackedPaths().isEmpty)

        try fixture.write("vendor/sub/untracked.txt", "scratch")
        #expect(try fixture.repository.dirtyTrackedPaths().isEmpty)
    }
}
