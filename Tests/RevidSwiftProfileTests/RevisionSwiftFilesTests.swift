import Foundation
import RevidCore
@testable import RevidSwiftProfile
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
            repository: fixture.repository,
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
}
