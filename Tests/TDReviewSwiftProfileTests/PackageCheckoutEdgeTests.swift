import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// ``PackageCheckout`` and ``CheckoutWalk`` one condition at a time: each package here lists other tests when its
/// condition is left out.
@Suite("td-review inventory: each condition of the walk over a package's files (ID-1, D20, D26)")
struct PackageCheckoutEdgeTests {
    private typealias Layouts = LayoutWholeDirectoryTests

    private static let notUTF8 = Data([0x2F, 0x2F, 0xE9, 0x0A])

    // MARK: - Directories

    @Test("An empty Tests/, or one with only a hidden file, is where SwiftPM looks: tests in Sources/ are no target's")
    func testsWithoutFiles() throws {
        let package = try CheckoutFixture(CheckoutFixture.pair, ["Sources/Kit/A.swift", "Sources/KitTests/T.swift"])
        defer { package.remove() }
        #expect(try package.listed() == ["KitTests Sources/KitTests/T.swift"])
        try package.makeDirectory("Tests")
        #expect(try package.listed().isEmpty)
        try package.fixture.write("Tests/.gitkeep", "")
        #expect(try package.listed().isEmpty)
        #expect(try package.committed().tests.isEmpty)
    }

    @Test("Without Tests/, a test target is found in each of SwiftPM's source directories",
          arguments: ["Sources", "Source", "src", "srcs"])
    func sourceDirectory(name: String) throws {
        let package = try CheckoutFixture(CheckoutFixture.pair, ["\(name)/Kit/A.swift", "\(name)/KitTests/T.swift"])
        defer { package.remove() }
        #expect(try package.listed() == ["KitTests \(name)/KitTests/T.swift"])
    }

    @Test("path: may be spelled with ./ or a slash, or be the package's root", arguments: ["./Checks", "Checks/", "."])
    func pathSpelling(path: String) throws {
        let package = try CheckoutFixture(
            CheckoutFixture.manifest(testsWith: "path: \"\(path)\", exclude: [\"Package.swift\"]"), ["Checks/T.swift"]
        )
        defer { package.remove() }
        #expect(try package.listed() == ["KitTests Checks/T.swift"])
        #expect(try package.committed().tests == ["KitTests Checks/T.swift"])
    }

    /// `swift package describe` lists the first two and no source for the third.
    @Test("A path: below a hidden folder is followed; a hidden folder as the target's own is not", arguments: [
        (".checks/KitTests", 1), (".github/tests", 1), ("Dev/.checks", 0),
    ])
    func hiddenPath(path: String, count: Int) throws {
        let package = try CheckoutFixture(
            CheckoutFixture.manifest(testsWith: "path: \"\(path)\""), ["\(path)/T.swift", "\(path)/.off/O.swift"]
        )
        defer { package.remove() }
        #expect(try package.listed() == Array(repeating: "KitTests \(path)/T.swift", count: count))
    }

    @Test("A directory that can't be read matters only where a test target may use it", arguments: [
        ("Private", false), ("Plugins/Z", false), ("Tests/Other", false), ("Tests/KitTests/Old", false),
        ("Tests/KitTests/Sub", true),
    ])
    func unreadable(path: String, isError: Bool) throws {
        let package = try CheckoutFixture(
            CheckoutFixture.manifest(testsWith: "exclude: [\"Old\"]"),
            ["Tests/KitTests/T.swift"], links: ["Docs": "Private"]
        )
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: package.url(path).path)
            package.remove()
        }
        try package.makeDirectory(path, permissions: 0)
        if isError {
            #expect(throws: (any Error).self) { try package.listed() }
        } else {
            #expect(try package.listed() == ["KitTests Tests/KitTests/T.swift"])
        }
    }

    @Test("A Tests/ that can't be read is an error, with targets in folders of their own, a fallback or no manifest",
          arguments: [
              Layouts.manifest("\(Layouts.pair), .testTarget(name: \"SlowTests\")"),
              Layouts.dynamic("\n    .testTarget(name: \"SlowTests\"),"), nil,
          ])
    func unreadableTests(manifest: String?) throws {
        let package = try CheckoutFixture(manifest ?? "", ["Tests/KitTests/T.swift"])
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: package.url("Tests").path)
            package.remove()
        }
        if manifest == nil {
            try FileManager.default.removeItem(at: package.url("Package.swift"))
        }
        try package.makeDirectory("Tests", permissions: 0)
        #expect(throws: (any Error).self) { try package.listed() }
    }

    @Test("A directory around a production target alone may be unreadable")
    func unreadableProduction() throws {
        let manifest = Layouts.manifest(".target(name: \"Kit\", path: \"Lib/Kit\"), .testTarget(name: \"KitTests\")")
        let package = try CheckoutFixture(manifest, ["Tests/T.swift"])
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: package.url("Lib").path)
            package.remove()
        }
        try package.makeDirectory("Lib", permissions: 0)
        #expect(try package.listed() == ["KitTests Tests/T.swift"])
    }

    @Test("Directories that no target can use are not looked into, nor by a link")
    func unusedDirectories() throws {
        let package = try CheckoutFixture(
            CheckoutFixture.pair,
            ["Tests/T.swift", "Docs/A.swift"], links: ["Docs/gone.swift": "absent", "Manual": "Docs"]
        )
        defer { package.remove() }
        let checkout = try PackageCheckout(at: package.fixture.root)
        #expect(checkout.warnings.isEmpty)
        #expect(checkout.disclosures == [
            SwiftPackageLayout.staticManifestDisclosure, SwiftPackageLayout.testSupportNotInferredDisclosure,
        ])
    }

    @Test("Without a manifest, a file named Tests makes no package")
    func testsIsAFile() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Tests", "")
        #expect(throws: UnreadablePackageError.self) { try PackageCheckout(at: fixture.root) }
    }

    // MARK: - Files

    @Test("A test file that is not UTF-8 is skipped with a warning, as at a commit; an excluded one is not read")
    func notUTF8() throws {
        let package = try CheckoutFixture(
            CheckoutFixture.manifest(testsWith: "exclude: [\"Old\"]"), ["Tests/KitTests/T.swift"]
        )
        defer { package.remove() }
        try package.fixture.write("Tests/KitTests/Old/O.swift", Self.notUTF8)
        #expect(try PackageCheckout(at: package.fixture.root).warnings.isEmpty)
        try package.fixture.write("Tests/KitTests/U.swift", Self.notUTF8)
        #expect(try package.listed() == ["KitTests Tests/KitTests/T.swift"])
        #expect(try PackageCheckout(at: package.fixture.root).warnings == [
            "skipped Tests/KitTests/U.swift: not valid UTF-8, so its tests are not inventoried",
        ])
    }

    @Test("A manifest that is not UTF-8 is read as at a commit: not static")
    func manifestNotUTF8() throws {
        let manifest = CheckoutFixture.manifest(testsWith: "path: \"Checks\"")
        let package = try CheckoutFixture(manifest, ["Checks/T.swift", "Tests/OtherTests/O.swift"])
        defer { package.remove() }
        try package.fixture.write("Package.swift", Data(manifest.utf8) + Self.notUTF8)
        let listed = try package.listed()
        #expect(listed == ["OtherTests Tests/OtherTests/O.swift"])
        #expect(try package.committed().tests == listed)
    }

    @Test("A named pipe is no file")
    func pipe() throws {
        let package = try CheckoutFixture(CheckoutFixture.pair, ["Tests/T.swift"])
        defer { package.remove() }
        #expect(mkfifo(package.url("Tests/P.swift").path, 0) == 0)
        #expect(try package.listed() == ["KitTests Tests/T.swift"])
    }
}
