import Foundation
import RevidCore
import Testing

/// NFR-4: writing a commit's tree into a scratch directory leaves the checkout and its index alone.
@Suite("Workspace export: a commit's tree, without touching the checkout (NFR-4)")
struct GitExportTests {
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

        let target = FileManager.default.temporaryDirectory.appendingPathComponent("revid-export-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: target) }
        try fixture.repository.export(base, to: target.path)

        #expect(try String(contentsOf: target.appendingPathComponent("Package.swift"), encoding: .utf8) == "// base")
        // export-ignore is honoured by `git archive`, not by the export: the build may need the file.
        #expect(FileManager.default.fileExists(atPath: target.appendingPathComponent("Sources/A.swift").path))
        #expect(!FileManager.default.fileExists(atPath: target.path + ".revid-index"))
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
        FileManager.default.temporaryDirectory.appendingPathComponent("revid-export-\(UUID().uuidString)")
    }

    @Test("The private index lives beside the target, so a committed file of any name is written as is")
    func indexOutsideTarget() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write(".revid-export-index", "mine")
        try fixture.write(".revid-index", "mine too")
        let commit = try fixture.commit("names")
        let target = Self.target()
        defer { try? FileManager.default.removeItem(at: target) }
        try fixture.repository.export(commit, to: target.path)
        #expect(try String(contentsOf: target.appendingPathComponent(".revid-export-index"), encoding: .utf8) == "mine")
        #expect(try String(contentsOf: target.appendingPathComponent(".revid-index"), encoding: .utf8) == "mine too")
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
}
