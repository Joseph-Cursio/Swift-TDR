import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D20's rules for the links ``CheckoutWalk`` meets on disk, each beside what classification reads at a commit.
@Suite("td-review inventory follows links as classification does (ID-1, D20)")
struct PackageCheckoutLinkTests {
    private typealias Layouts = LayoutWholeDirectoryTests

    @Test("A link named after the target is its root, wherever it leads (D26)", arguments: ["absent", ".", "../Empty"])
    func linkAsRoot(target: String) throws {
        let package = try CheckoutFixture(
            CheckoutFixture.pair, ["Sources/A.swift", "Tests/T.swift"], links: ["Tests/KitTests": target]
        )
        defer { package.remove() }
        try package.makeDirectory("Empty")
        #expect(try package.listed().isEmpty)
    }

    @Test("Links that are not followed are named in a warning")
    func linkWarnings() throws {
        let package = try CheckoutFixture(
            CheckoutFixture.pair, ["Tests/T.swift"], links: ["Tests/gone.swift": "absent.swift", "Tests/Self": "."]
        )
        defer { package.remove() }
        let checkout = try PackageCheckout(at: package.fixture.root)
        #expect(checkout.warnings == [
            "1 symbolic link(s) could not be resolved and were skipped (D20): Tests/gone.swift",
            "1 symbolic link(s) to an enclosing directory were not followed (D20): Tests/Self",
        ])
        #expect(!checkout.disclosures.contains(LinkedFileNames.disclosure))
    }

    @Test("A linked file in a directory that the target reaches twice is listed once")
    func fileLinkTwice() throws {
        let package = try CheckoutFixture(
            CheckoutFixture.pair,
            ["Shared/T.swift"], links: ["Tests/Sub/T.swift": "../../Shared/T.swift", "Tests/Link": "Sub"]
        )
        defer { package.remove() }
        #expect(try package.listed() == ["KitTests Tests/Sub/T.swift"])
        #expect(try package.committed().tests == ["KitTests Tests/Sub/T.swift"])
    }

    @Test("A link to a directory whose name begins its own directory's name is no link to one around it")
    func namePrefix() throws {
        let package = try CheckoutFixture(
            Layouts.manifest("\(Layouts.pair), .testTarget(name: \"KitTestsSlow\")"), ["Tests/KitTests/T.swift"],
            links: ["Tests/KitTestsSlow/Shared": "../KitTests"]
        )
        defer { package.remove() }
        let expected = ["KitTests Tests/KitTests/T.swift", "KitTestsSlow Tests/KitTestsSlow/Shared/T.swift"]
        #expect(try package.listed() == expected)
        #expect(try package.committed().tests == expected)
    }

    @Test("Links are followed eight deep, as at a commit")
    func nesting() throws {
        var links = ["Tests/L": "../Shared/d1"]
        for index in 1...9 {
            links["Shared/d\(index)/L"] = "../d\(index + 1)"
        }
        let package = try CheckoutFixture(
            CheckoutFixture.pair, (1...10).map { "Shared/d\($0)/n\($0).swift" }, links: links
        )
        defer { package.remove() }
        let listed = try package.listed()
        #expect(listed.count == 8)
        #expect(try package.committed().tests == listed)
    }

    @Test("A circle of links is left where it closes, so an excluded file does not come back by it")
    func circle() throws {
        let package = try CheckoutFixture(
            CheckoutFixture.manifest(testsWith: "exclude: [\"L/one.swift\"]"),
            ["Shared/D/one.swift", "Shared/E/two.swift"],
            links: ["Tests/KitTests/L": "../../Shared/D", "Shared/D/M": "../E", "Shared/E/N": "../D"]
        )
        defer { package.remove() }
        #expect(try package.listed() == ["KitTests Tests/KitTests/L/M/two.swift"])
        #expect(try package.committed().tests == ["KitTests Tests/KitTests/L/M/two.swift"])
    }

    @Test("A directory outside the package linked twice is listed once, though its name begins with the package's")
    func outsideTwice() throws {
        let package = try CheckoutFixture(CheckoutFixture.pair, ["Tests/T.swift"])
        let sibling = URL(fileURLWithPath: package.fixture.root.path + "-Tests")
        defer {
            package.remove()
            try? FileManager.default.removeItem(at: sibling)
        }
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: false)
        try FileManager.default.copyItem(
            at: package.url("Tests/T.swift"), to: sibling.appendingPathComponent("T.swift")
        )
        for name in ["A", "B"] {
            try package.fixture.symlink("Tests/\(name)", to: sibling.path)
        }
        #expect(try package.listed().sorted() == ["KitTests Tests/A/T.swift", "KitTests Tests/T.swift"])
    }

    @Test("The exclusion line of a version-specific manifest leaves out a file that a link brings back (D25)")
    func versionSpecificExclusion() throws {
        let package = try CheckoutFixture(
            CheckoutFixture.pair,
            ["Sources/Kit/A.swift", "Tests/KitTests/Sub/T.swift"], links: ["Tests/KitTests/Link": "Sub"]
        )
        defer { package.remove() }
        try package.fixture.write("Package@swift-6.swift", """
            // swift-tools-version:6.0
            import PackageDescription
            let used: [Target.Dependency] = ["Kit"]
            let package = Package(name: "Kit", targets: [
                .target(name: "Kit"), .testTarget(name: "KitTests", dependencies: used, exclude: ["Sub"]),
            ])
            """)
        let checkout = try PackageCheckout(at: package.fixture.root)
        #expect(checkout.snapshot().entries.map(\.file) == ["Tests/KitTests/Link/T.swift"])
        #expect(try checkout.disclosures == package.committed().disclosures)
    }
}
