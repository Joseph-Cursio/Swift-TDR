import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// Regressions found by review of the hybrid arms (SW-9, EX-3, EX-4, EX-6, NFR-1).
@Suite("Hybrid arms: review regressions")
struct HybridReviewRegressionTests {
    private static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Lib",
            products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [
                .target(name: "Lib"),
                .target(name: "Base", dependencies: ["Lib"]),
                .target(name: "Helpers", dependencies: ["Base"]),
                .testTarget(name: "LibTests", dependencies: ["Lib", "Helpers"]),
            ]
        )
        """
    private static let paths = [
        "Package.swift", "Sources/Lib/Lib.swift", "Sources/Base/B.swift", "Sources/Helpers/H.swift",
        "Tests/LibTests/A.swift",
    ]

    private static func side(_ manifest: String, paths: [String] = paths) -> SwiftPackageSide {
        SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths), manifest: manifest,
            manifestName: "Package.swift", paths: paths
        )
    }

    @Test("A CRLF manifest that changes only a comment does not gate; its tools version reads normally")
    func crlf() {
        let crlf = Self.manifest.replacingOccurrences(of: "\n", with: "\r\n")
        let commented = crlf.replacingOccurrences(of: "name: \"Lib\",\r\n", with: "name: \"Lib\", // note\r\n")
        #expect(ManifestDigest.toolsVersion(crlf) == "6.0")
        let drift = ManifestDrift(base: Self.side(crlf), head: Self.side(commented))
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated.isEmpty)
    }

    @Test("A target named Context stays static; trailing commas and a Target. prefix are formatting")
    func identifiersAndFormatting() {
        let named = Self.manifest.replacingOccurrences(of: "\"Base\"", with: "\"Context\"")
        #expect(ManifestDigest(named).isStatic)
        let formatted = Self.manifest
            .replacingOccurrences(of: "[\"Lib\", \"Helpers\"]", with: "[\"Lib\", \"Helpers\",]")
            .replacingOccurrences(of: ".testTarget(name: \"LibTests\"", with: "Target.testTarget(name: \"LibTests\"")
        let drift = ManifestDrift(base: Self.side(Self.manifest), head: Self.side(formatted))
        #expect(drift.gated.isEmpty)
        #expect(drift.packageLevel.isEmpty)
    }

    @Test("A support target behind a gated support target is gated too, not swapped")
    func supportChain() {
        let head = Self.manifest.replacingOccurrences(
            of: ".target(name: \"Base\", dependencies: [\"Lib\"])",
            with: ".target(name: \"Base\", dependencies: [\"Lib\"], swiftSettings: [.define(\"X\")])"
        )
        let drift = ManifestDrift(base: Self.side(Self.manifest), head: Self.side(head))
        #expect(drift.gated == [
            "Base": "target-declaration", "Helpers": "support-declaration", "LibTests": "support-declaration",
        ])
    }

    @Test("Emptying a gated target leaves a production target nested in its root alone")
    func nestedProductionRoot() {
        let nested = """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(
                name: "P",
                products: [.library(name: "Core", targets: ["Core"])],
                targets: [
                    .target(name: "Core", path: "Tests/AllTests/Core"),
                    .testTarget(
                        name: "AllTests", dependencies: ["Core"], path: "Tests/AllTests", exclude: ["Core"]
                    ),
                ]
            )
            """
        let files = ["Package.swift", "Tests/AllTests/Core/C.swift", "Tests/AllTests/T.swift"]
        let side = Self.side(nested, paths: files)
        let plan = OverlayPlan(production: side, tests: side, gated: ["AllTests": "overlay"])
        #expect(plan.emptiedFiles == ["Tests/AllTests/T.swift"])
    }

    @Test("A swap never deletes through a symbolic link: the link itself is swapped")
    func links() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-links-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for directory in ["Data", "Tests"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(directory), withIntermediateDirectories: true
            )
        }
        try FileManager.default.createSymbolicLink(
            atPath: root.appendingPathComponent("Tests/Shared").path, withDestinationPath: "../Data"
        )
        let wanted = ["Tests/Shared/data.txt", "Tests/Other/x"]
        let collapsed = HybridOverlay.collapseLinks(wanted, packageRoot: root.path)
        #expect(collapsed == ["Tests/Other/x", "Tests/Shared"])
        #expect(HybridOverlay.isReachedThroughLink("Tests/Shared/data.txt", packageRoot: root.path))
    }

    @Test("DNC context: an extension gets the suite's stored properties; computed and static ones are not context")
    func contextRules() {
        let source = """
            import Testing
            struct S {
                let stored = 1
                var computed: Int { 2 }
                static let shared = 3
                var observed = 0 { didSet {} }
            }
            extension S {
                @Test func a() {}
            }
            """
        let spans = DNCContextFinder.context(ofTestAt: 9, in: source)
        #expect(spans.contains(LineSpan(start: 3, end: 3)))
        #expect(spans.contains(LineSpan(start: 6, end: 6)))
        #expect(!spans.contains { $0.start == 4 || $0.start == 5 })
    }

    @Test("NFR-1, EX-6: the scrub keeps a cell's selection run and full-run cell and scrubs selection results")
    func scrubKeepsSelection() {
        let scrubber = RunPathScrubber(scratch: "/var/T/td-review-arms/ABC")
        let full = CellResult(outcome: .fail(site: .assertion), log: "/var/T/td-review-arms/ABC/x")
        let row = MatrixRow(
            key: TestKey(module: "M", suitePath: [], name: "t()"), baseKey: nil, headKey: nil, changeClass: .new,
            framework: "swift-testing", file: "f",
            cells: [ArmCell(arm: .r11, cell: CellResult(outcome: .pass), run: .selection, fullRunCell: full)]
        )
        let cell = scrubber.scrub(row).cells[0]
        #expect(cell.run == .selection)
        #expect(cell.fullRunCell?.log == "<run>/x")
        let key = TestKey(module: "M", suitePath: [], name: "t()")
        let arm = ArmResult(arm: .r11, status: .ran, selectionTests: [
            TestRunResult(
                key: key, runnerID: "M.t()", file: nil,
                cell: CellResult(outcome: .crash, log: "/var/T/td-review-arms/ABC/y")
            ),
        ])
        #expect(scrubber.scrub(arm).selectionTests.first?.cell?.log == "<run>/y")
    }

    @Test("EX-13: B1 decided from the first runs stands, and R00's full-run cell counts, not its selection cell")
    func baseBrokenDecided() {
        let builder = MatrixBuilder(tier: .two, arms: []).decidingBaseBroken(nil)
        let red = CellResult(outcome: .fail(site: .assertion))
        let row = MatrixRow(
            key: TestKey(module: "M", suitePath: [], name: "t()"), baseKey: nil, headKey: nil, changeClass: .unchanged,
            framework: "swift-testing", file: "f", cells: [ArmCell(arm: .r00, cell: red)]
        )
        #expect(builder.baseBroken([row]) == nil)
        let selected = MatrixRow(
            key: row.key, baseKey: nil, headKey: nil, changeClass: .dropped, framework: "swift-testing", file: "f",
            cells: [ArmCell(arm: .r00, cell: red, run: .selection, fullRunCell: CellResult(outcome: .pass))]
        )
        #expect(MatrixBuilder(tier: .two, arms: []).baseBroken([selected]) == nil)
    }
}
