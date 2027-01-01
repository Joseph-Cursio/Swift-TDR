import Foundation
import TDReviewCore
import Testing

/// NFR-4: writing a commit's tree into a scratch directory leaves the checkout and its index alone.
@Suite("Workspace export: a commit's tree, without touching the checkout (NFR-4)")
struct GitExportTests {
    @Test("NFR-13, E116: writing a workspace runs no hook of the repository, also one core.hooksPath names in its tree")
    func noHook() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("a.txt", "a\n")
        let ran = fixture.root.appendingPathComponent("ran")
        try fixture.write(".githooks/post-index-change", "#!/bin/sh\ntouch '\(ran.path)'\n")
        let hook = fixture.root.appendingPathComponent(".githooks/post-index-change").path
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)
        let commit = try fixture.commit("init")
        try fixture.git("config", "core.hooksPath", ".githooks")
        try fixture.git("-c", "core.hooksPath=.githooks", "read-tree", "HEAD")
        #expect(FileManager.default.fileExists(atPath: ran.path), "git itself runs the hook")
        try FileManager.default.removeItem(at: ran)

        let target = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-hook-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: target) }
        _ = try GitRepository.discover(containing: fixture.root.path).export(commit, to: target.path)
        #expect(!FileManager.default.fileExists(atPath: ran.path))
    }

    @Test("The commit's files arrive, export-ignore included; the checkout's index and files do not change")
    func export() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "// base")
        try fixture.write("Sources/A.swift", "let a = 1")
        try fixture.write(".gitattributes", "Sources/A.swift export-ignore\n")
        let base = try fixture.commit("base")
        try fixture.write("Package.swift", "// head")
        try fixture.commit("head")
        try fixture.write("Package.swift", "// uncommitted")
        let indexBefore = try Data(contentsOf: fixture.root.appendingPathComponent(".git/index"))

        let target = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-export-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: target) }
        try fixture.repository.export(base, to: target.path)

        #expect(try String(contentsOf: target.appendingPathComponent("Package.swift"), encoding: .utf8) == "// base")
        // export-ignore is honoured by `git archive`, not by the export: the build may need the file.
        #expect(FileManager.default.fileExists(atPath: target.appendingPathComponent("Sources/A.swift").path))
        #expect(!FileManager.default.fileExists(atPath: target.path + ".td-review-index"))
        #expect(try Data(contentsOf: fixture.root.appendingPathComponent(".git/index")) == indexBefore)
        let checkout = try String(contentsOf: fixture.root.appendingPathComponent("Package.swift"), encoding: .utf8)
        #expect(checkout == "// uncommitted")
    }

    @Test("A revision that looks like an option is refused")
    func optionLike() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        #expect(throws: GitError.self) {
            try fixture.repository.export("--output=/tmp/x", to: NSTemporaryDirectory())
        }
    }

    private static func target() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("td-review-export-\(UUID().uuidString)")
    }

    @Test("The private index lives beside the target, so a committed file of any name is written as is")
    func indexOutsideTarget() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write(".td-review-export-index", "mine")
        try fixture.write(".td-review-index", "mine too")
        let commit = try fixture.commit("names")
        let target = Self.target()
        defer { try? FileManager.default.removeItem(at: target) }
        try fixture.repository.export(commit, to: target.path)
        for (name, text) in [(".td-review-export-index", "mine"), (".td-review-index", "mine too")] {
            #expect(try String(contentsOf: target.appendingPathComponent(name), encoding: .utf8) == text)
        }
    }

    @Test("Paths that differ only in case are written and reported, not an error")
    func caseCollisions() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("docs/Notes.md", "upper")
        try fixture.commit("upper")
        let blob = try fixture.git(["hash-object", "-w", "--stdin"], input: Data("lower".utf8))
        try fixture.git("update-index", "--add", "--cacheinfo", "100644,\(blob),docs/notes.md")
        let commit = try fixture.commitIndex("lower")
        let target = Self.target()
        defer { try? FileManager.default.removeItem(at: target) }
        let report = try fixture.repository.export(commit, to: target.path)
        #expect(report.caseCollisions == [["docs/Notes.md", "docs/notes.md"]])
    }

    @Test("A submodule is written from its repository in the checkout; one without it is reported empty")
    func submodules() throws {
        let library = try GitFixture()
        defer { library.remove() }
        try library.write("Package.swift", "// util")
        let libraryCommit = try library.commit("util")
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "// app")
        try fixture.commit("app")
        try fixture.git("clone", "--quiet", library.resolvedRoot, "deps/Util")
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(libraryCommit),deps/Util")
        let missing = String(repeating: "1", count: 40)
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(missing),deps/Gone")
        let commit = try fixture.commitIndex("submodules")
        let target = Self.target()
        defer { try? FileManager.default.removeItem(at: target) }
        let report = try fixture.repository.export(commit, to: target.path)
        #expect(report.writtenSubmodules == ["deps/Util"])
        #expect(report.missingSubmodules == ["deps/Gone"])
        let util = try String(contentsOf: target.appendingPathComponent("deps/Util/Package.swift"), encoding: .utf8)
        #expect(util == "// util")
    }

    @Test("SW-8: a path-limited export writes only the requested subtrees with fresh times and reports gitlinks")
    func pathExport() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Sources/A.swift", "prod")
        try fixture.write("Tests/T/B.swift", "test")
        try fixture.write("Tests/Other/C.swift", "other")
        try fixture.commit("tree")
        let gitlink = "160000,\(String(repeating: "2", count: 40)),Tests/T/Sub"
        try fixture.git("update-index", "--add", "--cacheinfo", gitlink)
        let commit = try fixture.commitIndex("gitlink")
        let target = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-paths-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: target) }
        let before = Date().addingTimeInterval(-1)
        let result = try fixture.repository.export(commit, to: target.path, paths: ["Tests/T"])
        #expect(result.written == ["Tests/T/B.swift"])
        #expect(result.gitlinks == ["Tests/T/Sub"])
        #expect(!FileManager.default.fileExists(atPath: target.appendingPathComponent("Sources/A.swift").path))
        #expect(!FileManager.default.fileExists(atPath: target.appendingPathComponent("Tests/Other/C.swift").path))
        let written = target.appendingPathComponent("Tests/T/B.swift").path
        let modified = try FileManager.default.attributesOfItem(atPath: written)[.modificationDate] as? Date
        #expect((modified ?? .distantPast) >= before)
    }

    @Test("EX-3: gitlinks under given prefixes are listed without touching anything")
    func gitlinks() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Tests/T/A.swift", "a")
        try fixture.commit("tree")
        let sha = String(repeating: "3", count: 40)
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(sha),Tests/T/Vendor")
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(sha),Deps/Other")
        let commit = try fixture.commitIndex("links")
        #expect(try fixture.repository.gitlinks(commit, under: ["Tests/T"]) == ["Tests/T/Vendor"])
        #expect(try fixture.repository.gitlinks(commit, under: ["Sources"]).isEmpty)
    }
}
