import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E155: which test targets the new code still has, where the two manifests can't both be read.
@Suite("E155: the head's test targets, from two commits")
struct HeadTestTargetsTests {
    /// Two test targets, one of them in a folder with another name.
    private static let readable = """
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(name: "P", targets: [
            .target(name: "Lib"),
            .testTarget(name: "LibTests", dependencies: ["Lib"]),
            .testTarget(name: "StockTests", dependencies: ["Lib"], path: "Tests/Stock"),
        ])
        """
    private static let withoutStock = readable.replacingOccurrences(
        of: "    .testTarget(name: \"StockTests\", dependencies: [\"Lib\"], path: \"Tests/Stock\"),\n", with: ""
    )
    /// The same targets, made by a function, so neither their names nor their folders can be read.
    private static let computed = """
        // swift-tools-version: 6.0
        import PackageDescription

        func tests(_ name: String, _ folder: String) -> Target {
            .testTarget(name: name, dependencies: ["Lib"], path: folder)
        }
        let package = Package(name: "P", targets: [
            .target(name: "Lib"), tests("LibTests", "Tests/LibTests"), tests("StockTests", "Tests/Stock"),
        ])
        """
    private static let stock = "Tests/Stock/StockTests.swift"

    /// Every target call can be read, but not the manifest, for the lines at its end.
    private static let conditional = """

        if ProcessInfo.processInfo.environment["NEVER_SET"] != nil {
            package.targets.removeAll { $0.name == "Lib" }
        }
        """
    /// The second target's tests in a folder that isn't under `Tests/`.
    private static let outside = "StockTests/StockTests.swift"

    private static func targets(
        _ base: String, _ head: String, stock: String = stock, stockAtHead: String? = stock
    ) throws -> [String] {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let tests = """
            import Lib
            import Testing
            @Test func two() { #expect(one + one == 2) }
            @Test func three() { #expect(one + 2 == 3) }

            """
        try fixture.write("Package.swift", base)
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1\n")
        try fixture.write("Tests/LibTests/LibTests.swift", "import Testing\n@Test func one() {}\n")
        try fixture.write(stock, tests)
        let old = try fixture.commit("base")
        try fixture.write("Package.swift", head)
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 2\n")
        if stockAtHead != stock {
            try fixture.delete(stock)
        }
        if let stockAtHead, stockAtHead != stock {
            try fixture.write(stockAtHead, tests)
        }
        let new = try fixture.commit("head")
        let targets = try targets(fixture.repository, base: old, head: new)
        return try #require(targets)
    }

    /// The targets as `td-review pr` hands them to the findings.
    private static func targets(_ repository: GitRepository, base: String, head: String) throws -> [String]? {
        let selection = RevisionSelection(base: base, baseSelection: "given", head: head, headSelection: "given")
        let request = MatrixRequest(
            repository: repository, selection: selection, packagePrefix: "", tier: .two,
            settings: ArmSettings(scratchRoot: "/tmp"), toolVersion: "test"
        )
        let report = MatrixReport(
            header: SwiftMatrixPipeline.header(request), tier: .two,
            headline: MatrixHeadline(baseBroken: nil, changed: 0, total: 0, held: 0), rows: [], arms: [],
            repetition: RepetitionProtocol(runs: 3, repeatedRows: 0), controls: [], changedPaths: [], disclosures: [],
            warnings: []
        )
        return SwiftMatrixPipeline.findingsContext(
            report, request: request, analysis: try SwiftMatrixPipeline.analysis(request), linkage: .notBuilt("x"),
            baseBroken: nil
        ).headTestModules
    }

    @Test("Two manifests that can be read: the names they declare, whatever files are left")
    func readable() throws {
        #expect(try Self.targets(Self.readable, Self.readable) == ["LibTests", "StockTests"])
        #expect(try Self.targets(Self.readable, Self.readable, stockAtHead: nil) == ["LibTests", "StockTests"])
        #expect(try Self.targets(Self.readable, Self.withoutStock) == ["LibTests"])
        let renamed = Self.readable.replacingOccurrences(of: "\"StockTests\"", with: "\"LevelTests\"")
        #expect(try Self.targets(Self.readable, renamed) == ["LevelTests", "LibTests"])
    }

    @Test("A manifest that can't be read, on one side or both, removes no target whose folder still has tests")
    func unreadable() throws {
        #expect(try Self.targets(Self.readable, Self.computed).contains("StockTests"))
        #expect(try Self.targets(Self.computed, Self.readable).contains("Stock"))
        let literal = Self.readable + Self.conditional
        #expect(try Self.targets(literal, Self.computed).contains("StockTests"))
        #expect(try Self.targets(Self.computed, literal).contains("Stock"))
    }

    @Test("Nor one whose folder is outside Tests/, where such a manifest shows no tests")
    func outsideTests() throws {
        func moved(_ manifest: String) -> String {
            manifest.replacingOccurrences(of: "Tests/Stock", with: "StockTests")
        }
        let base = moved(Self.readable)
        for head in [base + Self.conditional, moved(Self.computed)] {
            let targets = try Self.targets(base, head, stock: Self.outside, stockAtHead: Self.outside)
            #expect(targets.contains("StockTests"))
        }
    }

    @Test("Nor one whose folder was renamed, when its tests are found there")
    func renamedFolder() throws {
        let head = Self.computed.replacingOccurrences(of: "Tests/Stock", with: "Tests/Level")
        #expect(try Self.targets(Self.computed, head, stockAtHead: "Tests/Level/StockTests.swift").contains("Stock"))
    }

    @Test("Nor one that it still names, without a test file")
    func namedWithoutFiles() throws {
        let literal = Self.readable + Self.conditional
        #expect(try Self.targets(literal, literal, stockAtHead: nil) == ["LibTests", "StockTests"])
    }

    @Test("It is removed when nothing of it is left, a name in a comment aside")
    func removed() throws {
        let without = Self.computed.replacingOccurrences(of: ", tests(\"StockTests\", \"Tests/Stock\")", with: "")
        for head in [without, without + "\n// \"StockTests\" is gone\n", Self.withoutStock + Self.conditional] {
            #expect(try Self.targets(Self.readable, head, stockAtHead: nil) == ["LibTests"])
        }
        #expect(try Self.targets(Self.computed, Self.withoutStock, stockAtHead: nil) == ["LibTests"])
    }

    @Test("And when every call was read and none names it, though another target has its files now")
    func merged() throws {
        let head = Self.withoutStock.replacingOccurrences(
            of: "dependencies: [\"Lib\"])", with: "dependencies: [\"Lib\"], path: \"Tests\")"
        )
        #expect(try Self.targets(Self.readable, head + Self.conditional) == ["LibTests"])
    }
}
