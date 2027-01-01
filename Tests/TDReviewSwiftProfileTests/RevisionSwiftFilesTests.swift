import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

@Suite("A revision's Swift files, read on demand")
struct RevisionSwiftFilesTests {
    @Test("Only the files asked for are read, in path order, with the layout's class")
    func picksByPlace() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Sources/L/B.swift", "let b = 1\n")
        try fixture.write("Pkg/Sources/L/A.swift", "let a = 1\n")
        try fixture.write("Pkg/Sources/L/Notes.md", "a\n")
        try fixture.write("Pkg/Tests/T/T.swift", "let t = 1\n")
        try fixture.write("Other/Sources/L/C.swift", "let c = 1\n")
        let commit = try fixture.commit("files")
        let files = RevisionSwiftFiles(
            texts: BlobTexts(fixture.repository),
            blobs: try fixture.repository.blobs(at: commit, under: "Pkg"),
            packagePrefix: "Pkg",
            layout: .conventional
        )
        #expect(files.files.map(\.path) == ["Sources/L/A.swift", "Sources/L/B.swift", "Tests/T/T.swift"])
        let production = try files.sources { $0.place.pathClass == .production }
        #expect(production.map(\.path) == ["Sources/L/A.swift", "Sources/L/B.swift"])
        #expect(production.map(\.contents) == ["let a = 1\n", "let b = 1\n"])
        #expect(try files.sources { $0.place.module == "T" }.map(\.path) == ["Tests/T/T.swift"])
        #expect(try files.sources { _ in false }.isEmpty)
    }

    /// A test class with an assumed superclass, between two revisions whose blobs differ at `path`. The repository
    /// isn't there, so any read of another file throws.
    private static func readsNothing(editing path: String) -> Bool {
        let text = "import Lib\nfinal class ATests: Fixture { func testA() {} }"
        let test = SourceFile(path: "Tests/LibTests/ATests.swift", contents: text)
        let blobs = ["Sources/Lib/Lib.swift": "1", "Sources/Tool/Tool.swift": "1", "Tests/LibTests/ATests.swift": "1"]
        let files = RevisionFiles(built: [test], unbuilt: [], layout: .conventional)
        let package = PackageSwiftFiles(
            repository: GitRepository(root: "/nonexistent"), packagePrefix: "", undecodablePaths: [],
            base: .init(blobs: blobs, layout: .conventional),
            head: .init(blobs: blobs.merging([path: "2"]) { $1 }, layout: .conventional)
        )
        return (try? SwiftTestInventory.snapshots(base: files, head: files, package: package)) != nil
    }

    @Test("D21: a superclass is looked up only when a file of a target that its file imports changed")
    func readsForSuperclass() {
        #expect(Self.readsNothing(editing: "README.md"))
        #expect(Self.readsNothing(editing: "Tests/LibTests/ATests.swift"))
        #expect(Self.readsNothing(editing: "Sources/Tool/Tool.swift"))
        #expect(!Self.readsNothing(editing: "Sources/Lib/Lib.swift"))
    }
}
