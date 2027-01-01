import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile

/// A package on disk, removed with ``remove()``.
struct CheckoutFixture {
    let fixture: PackageRepositoryFixture

    /// ``LayoutWholeDirectoryTests/pair``: a target and its tests, neither with a `path:`.
    static let pair = LayoutWholeDirectoryTests.manifest(LayoutWholeDirectoryTests.pair)

    /// A test in each of `files`, and `links`.
    init(_ manifest: String, _ files: [String], links: [String: String] = [:]) throws {
        fixture = try PackageRepositoryFixture()
        try fixture.write("Package.swift", manifest)
        for file in files {
            try fixture.write(file, "import Testing\n@Test func t() { #expect(1 == 1) }\n")
        }
        for (path, target) in links {
            try fixture.symlink(path, to: target)
        }
    }

    func url(_ path: String) -> URL { fixture.root.appendingPathComponent(path) }

    func makeDirectory(_ path: String, permissions: Int = 0o755) throws {
        try FileManager.default.createDirectory(at: url(path), withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url(path).path)
    }

    /// Each listed test's target and file.
    func listed() throws -> [String] {
        try PackageCheckout(at: fixture.root).snapshot().entries.map { "\($0.key.module) \($0.file)" }
    }

    /// The same for the package committed: what `td-review classify` reads.
    func committed() throws -> (tests: [String], disclosures: [String]) {
        let head = try fixture.commit("package")
        let side = try SwiftClassification.analyze(
            repository: fixture.repository, base: head, head: head, packagePrefix: ""
        ).head
        return (side.snapshot.entries.map { "\($0.key.module) \($0.file)" }, side.package.disclosures)
    }

    func remove() { fixture.remove() }

    /// A manifest whose test target has `arguments` after its name.
    static func manifest(testsWith arguments: String) -> String {
        LayoutWholeDirectoryTests.manifest(
            "\(LayoutWholeDirectoryTests.kit), .testTarget(name: \"KitTests\", \(arguments))"
        )
    }
}
