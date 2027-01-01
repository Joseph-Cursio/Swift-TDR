import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// Regressions from the M0 real-repository runs (E86, E89): a manifest that is not static but
/// unchanged (swift-numerics, swift-system), and SwiftPM's per-run temporary paths in a failed
/// manifest build (swift-custom-dump).
@Suite("Real-repository runs: unchanged dynamic manifests and SwiftPM temporary paths")
struct RealRepositoryRegressionTests {
    /// swift-numerics' shape: a top-level `let` used as `exclude:`, so the manifest is not
    /// static (D19).
    private static let dynamic = """
        // swift-tools-version:5.9
        import PackageDescription

        let excludedFilenames = ["CMakeLists.txt", "README.md"]

        let package = Package(
            name: "Numerics",
            products: [.library(name: "RealModule", targets: ["RealModule"])],
            targets: [
                .target(name: "RealModule", exclude: excludedFilenames),
                .target(name: "_TestSupport", dependencies: ["RealModule"], exclude: ["CMakeLists.txt"]),
                .testTarget(name: "RealTests", dependencies: ["_TestSupport"], exclude: ["CMakeLists.txt"]),
            ]
        )
        """
    private static let paths = [
        "Package.swift", "Sources/RealModule/Real.swift", "Sources/RealModule/CMakeLists.txt",
        "Sources/_TestSupport/Support.swift", "Tests/RealTests/RealTests.swift", "Tests/RealTests/CMakeLists.txt",
    ]

    private static func side(
        _ manifest: String, paths: [String] = paths, declarations: ClassificationDeclarations = .empty
    ) -> SwiftPackageSide {
        SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths, declarations: declarations),
            manifest: manifest, manifestName: "Package.swift", paths: paths
        )
    }

    @Test("E86: a manifest that is not static but unchanged gates nothing, and the overlay swaps Tests/<T>")
    func unchangedDynamicManifest() {
        #expect(SwiftPackageLayout.parse(manifest: Self.dynamic, paths: Self.paths).targets == nil)
        let drift = ManifestDrift(base: Self.side(Self.dynamic), head: Self.side(Self.dynamic))
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.packageLevelDetail == nil)
        #expect(drift.gated.isEmpty)
        #expect(drift.unreadButUnchanged)
        let plan = OverlayPlan(production: Self.side(Self.dynamic), tests: Self.side(Self.dynamic), gated: drift.gated)
        #expect(plan.swapRoots == ["Tests/RealTests"])
        #expect(plan.emptiedRoots.isEmpty)
    }

    @Test("E86: under an unchanged dynamic manifest, a test directory at one revision only is target-missing")
    func headOnlyTestDirectory() {
        // Test targets named from a list, so not every call is read with literals (D25): the
        // convention keeps `Tests/NewTests` a test target.
        let listed = """
            // swift-tools-version:5.9
            import PackageDescription

            let excludedFilenames = ["CMakeLists.txt", "README.md"]
            let testNames = ["RealTests", "NewTests"]

            let package = Package(
                name: "Numerics",
                products: [.library(name: "RealModule", targets: ["RealModule"])],
                targets: [
                    .target(name: "RealModule", exclude: excludedFilenames),
                    .target(name: "_TestSupport", dependencies: ["RealModule"], exclude: ["CMakeLists.txt"]),
                ] + testNames.map { .testTarget(name: $0, dependencies: ["_TestSupport"]) }
            )
            """
        let headPaths = Self.paths + ["Tests/NewTests/NewTests.swift"]
        let drift = ManifestDrift(base: Self.side(listed), head: Self.side(listed, paths: headPaths))
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated == ["NewTests": "target-missing"])
    }

    @Test("E86: a declared support target under Sources/ is swapped, not gated as overlapping production")
    func declaredSupportUnderFallback() {
        let declarations = ClassificationDeclarations(testSupport: ["_TestSupport"])
        let side = Self.side(Self.dynamic, declarations: declarations)
        let drift = ManifestDrift(base: side, head: side)
        #expect(drift.gated.isEmpty)
        let plan = OverlayPlan(production: side, tests: side, gated: drift.gated)
        #expect(Set(plan.swapRoots) == ["Sources/_TestSupport", "Tests/RealTests"])
        #expect(PackageTargets(side).productionRoots == ["Sources/RealModule"])
    }

    @Test("E86: a changed dynamic manifest is a package-level difference; an unchanged one reading files is not")
    func wording() throws {
        let changed = Self.dynamic.replacingOccurrences(of: "\"README.md\"", with: "\"README.md\", \"Notes.md\"")
        let drift = ManifestDrift(base: Self.side(Self.dynamic), head: Self.side(changed))
        let detail = try #require(drift.packageLevelDetail)
        #expect(detail == "package-level manifest difference (SW-9): the manifest is not static (D19) and changed, "
            + "so its declarations cannot be compared")
        #expect(!drift.unreadButUnchanged)

        let reading = Self.dynamic + "\nlet extra = FileManager.default.currentDirectoryPath\n"
        let gated = ManifestDrift(base: Self.side(reading), head: Self.side(reading))
        let readingDetail = try #require(gated.packageLevelDetail)
        #expect(readingDetail.hasPrefix("manifest not comparable (SW-9): "))
        #expect(!readingDetail.contains("difference"))

        let tools = ManifestDrift(
            base: Self.side(Self.dynamic.replacingOccurrences(of: "5.9", with: "6.0").replacingOccurrences(
                of: "exclude: excludedFilenames", with: "exclude: [\"CMakeLists.txt\"]"
            )),
            head: Self.side(Self.dynamic.replacingOccurrences(of: "exclude: excludedFilenames", with: "exclude: []"))
        )
        #expect(tools.packageLevelDetail == "package-level manifest difference (SW-9): tools version")
    }

    @Test("E86: the header line and the status details carry no deny-listed wording (FI-9)")
    func denyList() {
        let lines = [
            SwiftMatrixPipeline.unchangedManifestDisclosure,
            ManifestDrift(base: Self.side(Self.dynamic), head: Self.side(Self.dynamic + "\n")).packageLevelDetail ?? "",
        ]
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }

    @Test("NFR-1, E89: an invalid manifest's compile command is left out of the build error")
    func invalidManifestCommand() {
        let log = """
            /private/tmp/ws/Package.swift:56:8: error: 'treatAllWarnings(as:_:)' is unavailable
            error: 'workspace': Invalid manifest (compiled with: ["/usr/bin/swiftc", "-vfsoverlay", \
            "/var/folders/wg/x/T/TemporaryDirectory.1dGFzO/vfs.yaml", "Package.swift", "-o", \
            "/var/folders/wg/x/T/TemporaryDirectory.WV2t4Y/workspace-manifest"])
            """
        let reading = SwiftBuildLogParser.read(log, paths: PackagePaths(root: "/private/tmp/ws"))
        #expect(reading.unlocated == ["'workspace': Invalid manifest"])
        #expect(reading.errors.map(\.path) == ["Package.swift"])
        #expect(SwiftBuildLogParser.withoutCompileCommand("plain message") == "plain message")
    }

    @Test("NFR-1, E89: a SwiftPM temporary directory's random suffix is scrubbed everywhere the report carries")
    func temporaryDirectoryScrub() {
        let scrubber = RunPathScrubber(scratch: "/var/T/td-review-arms/ABC")
        let first = scrubber.scrub("at /var/folders/wg/x/T/TemporaryDirectory.1dGFzO/vfs.yaml")
        let second = scrubber.scrub("at /var/folders/wg/x/T/TemporaryDirectory.6RdFv9/vfs.yaml")
        #expect(first == "at /var/folders/wg/x/T/TemporaryDirectory.<tmp>/vfs.yaml")
        #expect(first == second)
        let arm = scrubber.scrub(ArmResult(
            arm: .r11, status: .buildFailed,
            buildDiagnostics: [IssueEvidence(location: nil, message: "/var/T/TemporaryDirectory.Ab12Cd/x")]
        ))
        #expect(arm.buildDiagnostics.first?.message == "/var/T/TemporaryDirectory.<tmp>/x")
    }

    // MARK: E106: swift-numerics 352

    /// swift-numerics 352's test class, trimmed: the generic helpers `testCosh` / `testSinh` hold the
    /// assertions `testFloat`, `testDouble` and `testFloat80` (under `#if`) run; the PR corrects one
    /// expectation in each and adds two cases. `head` is the PR's version.
    private static func elementaryFunctionTests(head: Bool) -> String {
        let coshCases = head
            ? """
                XCTAssert(huge.imaginary.isApproximatelyEqual(to: -mag))
                    huge = Complex<T>.cosh(Complex(-x, -.pi/4))
                    XCTAssert(huge.real.isApproximatelyEqual(to: mag))
                    XCTAssert(huge.imaginary.isApproximatelyEqual(to: mag))
                    huge = Complex<T>.cosh(Complex(x, -.pi/4))
                    XCTAssert(huge.real.isApproximatelyEqual(to: mag))
                    XCTAssert(huge.imaginary.isApproximatelyEqual(to: -mag))
                """
            : "XCTAssert(huge.imaginary.isApproximatelyEqual(to: mag))"
        let sinhCases = head
            ? """
                XCTAssert(huge.imaginary.isApproximatelyEqual(to: mag))
                    huge = Complex<T>.sinh(Complex(-x, -.pi/4))
                    XCTAssert(huge.real.isApproximatelyEqual(to: -mag))
                    XCTAssert(huge.imaginary.isApproximatelyEqual(to: -mag))
                    huge = Complex<T>.sinh(Complex(x, -.pi/4))
                    XCTAssert(huge.real.isApproximatelyEqual(to: mag))
                    XCTAssert(huge.imaginary.isApproximatelyEqual(to: -mag))
                """
            : "XCTAssert(huge.imaginary.isApproximatelyEqual(to: -mag))"
        return elementaryFunctionTemplate
            .replacingOccurrences(of: "{coshCases}", with: coshCases)
            .replacingOccurrences(of: "{sinhCases}", with: sinhCases)
    }

    /// ``elementaryFunctionTests(head:)``'s class with `{coshCases}` and `{sinhCases}` for the
    /// lines the PR changes.
    private static let elementaryFunctionTemplate = """
        import XCTest
        import ComplexModule
        import RealModule

        final class ElementaryFunctionTests: XCTestCase {
          func testExp<T: Real & FixedWidthFloatingPoint>(_ type: T.Type) {
            XCTAssertEqual(1, Complex<T>.exp(Complex( 0, 0)))
            XCTAssertFalse(Complex<T>.exp(Complex(.infinity, .nan)).isFinite)
          }

          func testCosh<T: Real & FixedWidthFloatingPoint>(_ type: T.Type) {
            XCTAssertEqual(1, Complex<T>.cosh(Complex( 0, 0)))
            XCTAssertFalse(Complex<T>.cosh(Complex( .infinity, 0)).isFinite)
            let x = T.log(.greatestFiniteMagnitude) + T.log(18/8)
            let mag = T.greatestFiniteMagnitude/T.sqrt(2) * (9/8)
            var huge = Complex<T>.cosh(Complex(x, .pi/4))
            XCTAssert(huge.real.isApproximatelyEqual(to: mag))
            XCTAssert(huge.imaginary.isApproximatelyEqual(to: mag))
            huge = Complex<T>.cosh(Complex(-x, .pi/4))
            XCTAssert(huge.real.isApproximatelyEqual(to: mag))
            {coshCases}
          }

          func testSinh<T: Real & FixedWidthFloatingPoint>(_ type: T.Type) {
            XCTAssertEqual(0, Complex<T>.sinh(Complex( 0, 0)))
            XCTAssertFalse(Complex<T>.sinh(Complex( .infinity, 0)).isFinite)
            let x = T.log(.greatestFiniteMagnitude) + T.log(18/8)
            let mag = T.greatestFiniteMagnitude/T.sqrt(2) * (9/8)
            var huge = Complex<T>.sinh(Complex(x, .pi/4))
            XCTAssert(huge.real.isApproximatelyEqual(to: mag))
            XCTAssert(huge.imaginary.isApproximatelyEqual(to: mag))
            huge = Complex<T>.sinh(Complex(-x, .pi/4))
            XCTAssert(huge.real.isApproximatelyEqual(to: -mag))
            {sinhCases}
          }

          func testPowN<T: Real & FixedWidthFloatingPoint>(_ type: T.Type) {
            XCTAssertEqual(Complex<T>.pow(.zero, -1), .infinity)
          }

          func testFloat() {
            testExp(Float.self)
            testCosh(Float.self)
            testSinh(Float.self)
            testPowN(Float.self)
          }

          func testDouble() {
            testExp(Double.self)
            testCosh(Double.self)
            testSinh(Double.self)
            testPowN(Double.self)
          }

        #if (arch(i386) || arch(x86_64)) && !os(Windows) && !os(Android)
          func testFloat80() {
            testExp(Float80.self)
            testCosh(Float80.self)
            testSinh(Float80.self)
            testPowN(Float80.self)
          }
        #endif

          func testConstants() {
            XCTAssertEqual(Complex<Double>.zero, Complex(0, 0))
          }
        }
        """

    @Test("E106: swift-numerics 352's generic helpers fold, so its callers read Modified-assertive, not S3's support")
    func numerics352Helpers() throws {
        let path = "Tests/ComplexTests/ElementaryFunctionTests.swift"
        let result = RevisionPairFixture.classifyFile(
            path, base: Self.elementaryFunctionTests(head: false), head: Self.elementaryFunctionTests(head: true)
        )
        for name in ["testFloat", "testDouble", "testFloat80"] {
            let row = try RevisionPairFixture.row("ComplexTests.ElementaryFunctionTests/\(name)", in: result)
            #expect(row.changeClass == .modifiedAssertive)
            #expect(row.flags.contains(.foldedHelper))
            #expect(row.supportCauses.isEmpty)
            #expect(row.flags.contains(.configDependent) == (name == "testFloat80"))
            #expect(row.reasons.suffix(2) == [
                "assertion helper `ElementaryFunctionTests.testCosh` changed (E106)",
                "assertion helper `ElementaryFunctionTests.testSinh` changed (E106)",
            ])
        }
        let other = try RevisionPairFixture.row("ComplexTests.ElementaryFunctionTests/testConstants", in: result)
        #expect(other.changeClass == .unchanged)
        #expect(other.supportCauses.isEmpty)
        #expect(result.disclosures.contains("assertion helpers counted in their calling tests' bodies: 4 (E106)"))
    }
}
