import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// ID-1, D19, D20, D25, D26: `td-review inventory` reads a directory's test targets from its manifest. Each layout is
/// also committed, and classification's inventory of that commit must list the same tests.
@Suite("td-review inventory finds a package's tests as classification does (ID-1, D19, D26)")
struct PackageCheckoutTests {
    private typealias Layouts = LayoutWholeDirectoryTests

    /// A file with the Swift Testing test `name`.
    private static func test(_ name: String) -> String {
        "import Testing\n@Test func \(name)() { #expect(1 == 1) }\n"
    }

    /// The tests listed for a package with `manifest`, a test in each of `files` named after the file, and `links`.
    private static func listed(
        _ manifest: String?, _ files: [String], links: [String: String] = [:]
    ) throws -> (tests: [String], disclosures: [String]) {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        if let manifest {
            try fixture.write("Package.swift", manifest)
        }
        for file in files {
            let name = file.split(separator: "/").last?.split(separator: ".").first.map(String.init) ?? ""
            try fixture.write(file, test(name))
        }
        for (path, target) in links {
            try fixture.symlink(path, to: target)
        }
        let checkout = try PackageCheckout(at: fixture.root)
        let entries = checkout.snapshot().entries
        if manifest != nil {
            let head = try fixture.commit("package")
            let analysis = try SwiftClassification.analyze(
                repository: fixture.repository, base: head, head: head, packagePrefix: ""
            )
            #expect(entries.map(Self.line) == analysis.head.snapshot.entries.map(Self.line))
            #expect(checkout.disclosures == analysis.head.package.disclosures)
        }
        return (entries.map { "\($0.key.description) \($0.file)" }, checkout.disclosures)
    }

    private static func line(_ entry: InventoryEntry) -> [String] {
        [entry.key.description, entry.file, entry.bodyHash, entry.contextHash]
    }

    @Test("A lone target's tests directly in Tests/, or in a folder of any name, are listed (D26)", arguments: [
        Layouts.manifest(Layouts.pair), Layouts.dynamic(),
    ])
    func wholeDirectory(manifest: String) throws {
        let found = try Self.listed(manifest, ["Sources/A.swift", "Tests/flat.swift", "Tests/Unit/inside.swift"])
        #expect(found.tests == ["KitTests/flat() Tests/flat.swift", "KitTests/inside() Tests/Unit/inside.swift"])
    }

    @Test("Before tools version 5.9 no target has those files, so none is listed")
    func olderTools() throws {
        let found = try Self.listed(
            Layouts.manifest(Layouts.pair, tools: "5.8"), ["Sources/A.swift", "Tests/flat.swift"]
        )
        #expect(found.tests.isEmpty)
    }

    @Test("path: is followed, and excluded files and resources are not listed (D19)")
    func declaredPath() throws {
        let tests = ".testTarget(name: \"KitTests\", path: \"Checks/Unit\", exclude: [\"Old\"], "
            + "resources: [.copy(\"Data\")])"
        let found = try Self.listed(Layouts.manifest("\(Layouts.kit), \(tests)"), [
            "Sources/Kit/A.swift", "Checks/Unit/unit.swift", "Checks/Unit/Old/old.swift", "Checks/Unit/Data/data.swift",
            "Checks/Other/other.swift", "Tests/Stray/stray.swift",
        ])
        #expect(found.tests == ["KitTests/unit() Checks/Unit/unit.swift"])
        #expect(found.disclosures.first == SwiftPackageLayout.staticManifestDisclosure)
    }

    @Test("The manifest is the one SwiftPM selects (E84)")
    func versionSpecificManifest() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Layouts.manifest(Layouts.pair))
        try fixture.write(
            "Package@swift-6.swift", Layouts.manifest(".testTarget(name: \"NewTests\", path: \"New\")", tools: "6.0")
        )
        try fixture.write("Tests/KitTests/T.swift", Self.test("old"))
        try fixture.write("New/T.swift", Self.test("new"))
        let checkout = try PackageCheckout(at: fixture.root)
        #expect(checkout.snapshot().entries.map(\.key.description) == ["NewTests/new()"])
        #expect(checkout.disclosures.first?.contains("Package@swift-6.swift") == true)
    }

    @Test("Without Package.swift, each folder of Tests/ is a target, and the note says so")
    func noManifest() throws {
        let found = try Self.listed(nil, ["Tests/KitTests/unit.swift", "Tests/loose.swift"])
        #expect(found.tests == ["KitTests/unit() Tests/KitTests/unit.swift"])
        #expect(found.disclosures == [SwiftPackageLayout.noManifestDisclosure])
    }

    @Test("A directory with neither Package.swift nor Tests/, or none at all, is an error, not an empty list")
    func noPackage() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        #expect(throws: UnreadablePackageError.self) { try PackageCheckout(at: fixture.root) }
        #expect(throws: (any Error).self) { try PackageCheckout(at: fixture.root.appendingPathComponent("absent")) }
    }

    /// An empty folder is in no commit, so only the checkout can have one; `swift package describe` then roots the
    /// target there.
    @Test("An empty Tests/KitTests is the target's root, as SwiftPM has it (D26)")
    func emptyFolder() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Layouts.manifest(Layouts.pair))
        try fixture.write("Sources/A.swift", "")
        try fixture.write("Tests/T.swift", Self.test("loose"))
        #expect(try PackageCheckout(at: fixture.root).snapshot().entries.count == 1)
        try FileManager.default.createDirectory(
            at: fixture.root.appendingPathComponent("Tests/KitTests"), withIntermediateDirectories: false
        )
        #expect(try PackageCheckout(at: fixture.root).snapshot().entries.isEmpty)
    }

    @Test("Hidden files and folders are not listed: SwiftPM builds none")
    func hidden() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Layouts.manifest(Layouts.pair))
        for path in ["Tests/T.swift", "Tests/.off.swift", "Tests/.off/T.swift", ".build/checkouts/P/Tests/T.swift"] {
            try fixture.write(path, Self.test("t"))
        }
        #expect(try PackageCheckout(at: fixture.root).snapshot().entries.map(\.file) == ["Tests/T.swift"])
    }

    // MARK: - Links (D20)

    @Test("Linked files and directories are read under the link's path")
    func links() throws {
        let found = try Self.listed(
            Layouts.manifest(Layouts.pair), ["Sources/A.swift", "Shared/one.swift", "Shared/Sub/two.swift"],
            links: ["Tests/KitTests/one.swift": "../../Shared/one.swift", "Tests/KitTests/Sub": "../../Shared/Sub"]
        )
        #expect(found.tests == [
            "KitTests/one() Tests/KitTests/one.swift", "KitTests/two() Tests/KitTests/Sub/two.swift",
        ])
    }

    @Test("A linked Tests/ directory is read")
    func linkedTests() throws {
        let found = try Self.listed(
            Layouts.manifest(Layouts.pair), ["Sources/A.swift", "Checks/unit.swift"], links: ["Tests": "Checks"]
        )
        #expect(found.tests == ["KitTests/unit() Tests/unit.swift"])
    }

    @Test("A file that a target reaches by two paths is listed once")
    func linkedTwice() throws {
        let found = try Self.listed(
            Layouts.manifest(Layouts.pair), ["Sources/A.swift", "Tests/Sub/unit.swift"], links: ["Tests/Link": "Sub"]
        )
        #expect(found.tests == ["KitTests/unit() Tests/Sub/unit.swift"])
        #expect(found.disclosures.contains(LinkedFileNames.disclosure))
    }

    @Test("Links that go nowhere, round in a circle, or up to a directory around them are not followed")
    func unfollowedLinks() throws {
        let found = try Self.listed(
            Layouts.manifest(Layouts.pair),
            ["Sources/A.swift", "Tests/unit.swift", "Tests/A/a.swift", "Tests/B/b.swift"],
            links: ["Tests/gone.swift": "absent.swift", "Tests/Up": "..", "Tests/A/B": "../B", "Tests/B/A": "../A"]
        )
        #expect(found.tests == [
            "KitTests/a() Tests/A/a.swift", "KitTests/b() Tests/B/b.swift", "KitTests/unit() Tests/unit.swift",
        ])
    }

    @Test("A link out of the package is followed, as SwiftPM follows it")
    func linkOutside() throws {
        let outside = try PackageRepositoryFixture()
        let fixture = try PackageRepositoryFixture()
        defer {
            outside.remove()
            fixture.remove()
        }
        try fixture.write("Package.swift", Layouts.manifest(Layouts.pair))
        try outside.write("unit.swift", Self.test("unit"))
        try fixture.symlink("Tests/KitTests", to: outside.root.path)
        let entries = try PackageCheckout(at: fixture.root).snapshot().entries
        #expect(entries.map(\.file) == ["Tests/KitTests/unit.swift"])
    }

    @Test("A package path that is itself a link lists the same tests")
    func linkedRoot() throws {
        let fixture = try PackageRepositoryFixture()
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-link-\(UUID().uuidString)")
        defer {
            fixture.remove()
            try? FileManager.default.removeItem(at: link)
        }
        try fixture.write("Package.swift", Layouts.manifest(Layouts.pair))
        try fixture.write("Tests/Sub/T.swift", Self.test("unit"))
        try fixture.symlink("Tests/Link", to: "Sub")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: fixture.root)
        #expect(try PackageCheckout(at: link).snapshot() == PackageCheckout(at: fixture.root).snapshot())
        #expect(try PackageCheckout(at: link).snapshot().entries.map(\.file) == ["Tests/Sub/T.swift"])
    }
}
