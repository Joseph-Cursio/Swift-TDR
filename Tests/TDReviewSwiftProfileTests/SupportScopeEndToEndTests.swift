import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// CL-2, SW-14 through git, the inventory and the classifier: one helper edit, read with the
/// default target scope and with `callgraph` (E79).
@Suite("Support scope end to end: a helper edit under target and callgraph (CL-2, SW-14)")
struct SupportScopeEndToEndTests {
    private static let tests = """
        import Testing
        @testable import Lib

        @Suite struct ScaleTests {
            @Test func usesHelper() {
                #expect(scaled() > 0)
            }

            @Test func other() {
                #expect(add(1, 1) == 2)
            }
        }
        """

    private static func helpers(_ value: Int) -> String {
        "func scaled() -> Int { \(value) }\n"
    }

    private static func key(_ name: String) -> TestKey {
        TestKey(module: "LibTests", suitePath: ["ScaleTests"], name: name)
    }

    /// The repository and its three commits.
    private struct Commits {
        var fixture: PackageRepositoryFixture
        var base: String
        var head: String
        var manifest: String
    }

    /// Base, a head that edits the helper, and a third commit that also touches `Package.swift`.
    private static func commits() throws -> Commits {
        let fixture = try PackageRepositoryFixture()
        try fixture.write("Package.swift", CalcPackage.manifest)
        try fixture.write("Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("Tests/LibTests/ScaleTests.swift", tests)
        try fixture.write("Tests/LibTests/Helpers.swift", helpers(1))
        let base = try fixture.commit("base")
        try fixture.write("Tests/LibTests/Helpers.swift", helpers(2))
        let head = try fixture.commit("helper")
        try fixture.write("Package.swift", CalcPackage.manifest + "\n// touched\n")
        let manifest = try fixture.commit("manifest")
        return Commits(fixture: fixture, base: base, head: head, manifest: manifest)
    }

    private static func classes(_ result: ClassificationResult) -> [String: ChangeClass] {
        Dictionary(uniqueKeysWithValues: result.rows.map { ($0.key.name, $0.changeClass) })
    }

    @Test("Target scope marks both tests; callgraph marks only the caller and says narrowed")
    func helperEdit() throws {
        let commits = try Self.commits()
        defer { commits.fixture.remove() }
        let wide = try SwiftClassification.classify(
            repository: commits.fixture.repository, base: commits.base, head: commits.head, packagePrefix: ""
        )
        #expect(Self.classes(wide) == ["usesHelper()": .supportAffected, "other()": .supportAffected])
        #expect(wide.disclosures.contains(ClassificationDisclosures.supportScope))

        let narrow = try SwiftClassification.classify(
            repository: commits.fixture.repository, base: commits.base, head: commits.head, packagePrefix: "",
            supportScope: .callgraph
        )
        #expect(Self.classes(narrow) == ["usesHelper()": .supportAffected, "other()": .unchanged])
        let other = try #require(narrow.rows.first { $0.key == Self.key("other()") })
        #expect(other.flags.contains(.narrowed))
        let caller = try #require(narrow.rows.first { $0.key == Self.key("usesHelper()") })
        #expect(caller.supportCauses == [SupportCause(kind: .helper, path: "Tests/LibTests/Helpers.swift")])
        #expect(narrow.disclosures.contains(ClassificationDisclosures.supportScopeNarrowed))
        #expect(narrow.disclosures.contains { $0.contains("narrowed") })
    }

    @Test("A Package.swift change still marks both tests under callgraph")
    func manifestEdit() throws {
        let commits = try Self.commits()
        defer { commits.fixture.remove() }
        let result = try SwiftClassification.classify(
            repository: commits.fixture.repository, base: commits.head, head: commits.manifest, packagePrefix: "",
            supportScope: .callgraph
        )
        #expect(Self.classes(result) == ["usesHelper()": .supportAffected, "other()": .supportAffected])
        #expect(result.rows.allSatisfy { !$0.flags.contains(.narrowed) })
    }

    /// An XCTest class whose class-level setUp assigns `shared`; no test names `setUp`.
    private static func classSetUpTests(_ shared: Int) -> String {
        """
        import XCTest
        @testable import Lib

        final class ClassSetUpCase: XCTestCase {
            static var shared = 0
            override class func setUp() { super.setUp(); shared = \(shared) }
            override class func tearDown() { shared = 0; super.tearDown() }
            func testA() { XCTAssertEqual(Self.shared, 1) }
        }
        """
    }

    @Test("An edit to XCTest's class-level setUp still marks the class's tests under callgraph")
    func classLevelSetUpEdit() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", CalcPackage.manifest)
        try fixture.write("Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("Tests/LibTests/ClassSetUpCase.swift", Self.classSetUpTests(1))
        let base = try fixture.commit("base")
        try fixture.write("Tests/LibTests/ClassSetUpCase.swift", Self.classSetUpTests(2))
        let head = try fixture.commit("class setUp")
        let result = try SwiftClassification.classify(
            repository: fixture.repository, base: base, head: head, packagePrefix: "", supportScope: .callgraph
        )
        let row = try #require(result.rows.first { $0.key.name == "testA" })
        #expect(row.changeClass == .supportAffected)
        #expect(!row.flags.contains(.narrowed))
    }

    /// Two readers of `Fixtures/data.json`, one by literal and one through a helper that takes the
    /// name as a parameter, and a test that reads nothing.
    private static let resourceTests = """
        import Foundation
        import Testing
        @testable import Lib

        func load(_ name: String) -> URL? { Bundle.module.url(forResource: name, withExtension: "json") }

        @Suite struct ReaderTests {
            @Test func literal() { #expect(Bundle.module.url(forResource: "data", withExtension: "json") != nil) }
            @Test func viaHelper() { #expect(load("data") != nil) }
            @Test func other() { #expect(add(1, 1) == 2) }
        }
        """

    @Test("A resource edit under callgraph keeps the computed-name reader beside the literal one (E79)")
    func computedResourceReader() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", CalcPackage.manifest)
        try fixture.write("Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("Tests/LibTests/ReaderTests.swift", Self.resourceTests)
        try fixture.write("Tests/LibTests/Fixtures/data.json", "{\"value\": 1}\n")
        let base = try fixture.commit("base")
        try fixture.write("Tests/LibTests/Fixtures/data.json", "{\"value\": 2}\n")
        let head = try fixture.commit("data")
        let result = try SwiftClassification.classify(
            repository: fixture.repository, base: base, head: head, packagePrefix: "", supportScope: .callgraph
        )
        #expect(Self.classes(result) == [
            "literal()": .supportAffected, "viaHelper()": .supportAffected, "other()": .unchanged,
        ])
        let viaHelper = try #require(result.rows.first { $0.key.name == "viaHelper()" })
        #expect(!viaHelper.flags.contains(.narrowed))
    }

    @Test("td-review pr's classification takes the request's scope (MatrixRequest.supportScope)")
    func matrixRequestScope() throws {
        let commits = try Self.commits()
        defer { commits.fixture.remove() }
        var request = MatrixRequest(
            repository: commits.fixture.repository,
            selection: RevisionSelection(
                base: commits.base, baseSelection: "given", head: commits.head, headSelection: "given"
            ),
            packagePrefix: "", tier: .two, settings: ArmSettings(scratchRoot: "/tmp"), toolVersion: "test"
        )
        #expect(Self.classes(try SwiftMatrixPipeline.analysis(request).result)["other()"] == .supportAffected)
        request.supportScope = .callgraph
        let analysis = try SwiftMatrixPipeline.analysis(request)
        #expect(Self.classes(analysis.result) == ["usesHelper()": .supportAffected, "other()": .unchanged])
        #expect(analysis.result.disclosures.map(SwiftMatrixPipeline.prDisclosure).contains(
            ClassificationDisclosures.supportScopeNarrowed
        ))
    }
}
