import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Source text for a package whose layout only the manifest describes (D19, D20, SW-10).
private enum KitPackage {
    static let manifest = """
        // swift-tools-version:6.0
        import PackageDescription

        let package = Package(
            name: "Kit",
            products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [
                .target(name: "Lib"),
                .target(name: "TestKit", dependencies: ["Lib"]),
                .testTarget(name: "KitTests", dependencies: ["Lib", "TestKit"], path: "Tests", exclude: ["Fixtures"]),
            ]
        )
        """

    static let rootTests = """
        import Testing
        @testable import Lib

        @Suite struct RootTests {
            @Test func root() {
                #expect(add(1, 2) == 3)
            }
        }
        """

    static let nestedTests = """
        import Testing
        @testable import Lib

        @Suite struct NestedTests {
            @Test func nested() {
                #expect(add(2, 2) == 4)
            }
        }
        """

    static let fixtureTests = """
        import Testing

        @Suite struct FixtureTests {
            @Test func phantom() {
                #expect(Bool(true))
            }
        }
        """

    static func testKit(_ value: Int) -> String {
        "public func expectedSum() -> Int { \(value) }"
    }

    static func sharedTests(_ relation: String) -> String {
        """
        import Testing
        @testable import Lib

        @Suite struct SharedTests {
            @Test func shared() {
                #expect(add(1, 1) \(relation) 2)
            }
        }
        """
    }
}

/// End to end through git, the inventory, the comparator and the classifier.
///
/// Depends on `SwiftTestInventory.snapshot(of:)`, `SwiftBodyComparator` and
/// `ChangeClassifier.classify`; expectations follow docs/classification-decisions.md.
@Suite("td-review classify end to end: a tiny SwiftPM package between two commits")
struct SwiftClassificationEndToEndTests {
    private static let prefix = "Packages/Calc"

    /// Builds the two commits and classifies them.
    private static func classify() throws -> (ClassificationResult, PackageRepositoryFixture) {
        let fixture = try PackageRepositoryFixture()
        try fixture.write("\(prefix)/Package.swift", CalcPackage.manifest)
        try fixture.write("\(prefix)/Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("\(prefix)/Tests/LibTests/MathTests.swift", CalcPackage.baseMathTests)
        try fixture.write("\(prefix)/Tests/LibTests/Helpers.swift", CalcPackage.helpers(1))
        try fixture.write("\(prefix)/Tests/OtherTests/OtherTests.swift", CalcPackage.otherTests)
        try fixture.write("\(prefix)/README.md", "Calc")
        try fixture.write("Elsewhere/notes.txt", "outside the package")
        let base = try fixture.commit("base")

        try fixture.write("\(prefix)/Tests/LibTests/MathTests.swift", CalcPackage.headMathTests)
        try fixture.write("\(prefix)/Tests/LibTests/Helpers.swift", CalcPackage.helpers(2))
        try fixture.write("\(prefix)/README.md", "Calc, revised")
        try fixture.write("Elsewhere/notes.txt", "changed outside the package")
        let head = try fixture.commit("head")

        let result = try SwiftClassification.classify(
            repository: fixture.repository,
            base: base,
            head: head,
            packagePrefix: prefix
        )
        return (result, fixture)
    }

    private static func key(_ name: String, suite: String = "MathTests", module: String = "LibTests") -> TestKey {
        TestKey(module: module, suitePath: [suite], name: name)
    }

    @Test("Every row gets the class the decisions call for (CL-1, D1–D13)")
    func rowClasses() throws {
        let (result, fixture) = try Self.classify()
        defer { fixture.remove() }
        let classes = Dictionary(uniqueKeysWithValues: result.rows.map { ($0.key, $0.changeClass) })

        #expect(classes == [
            Self.key("addsSmallNumbers()"): .modifiedAssertive,
            Self.key("addsWithLocal()"): .modifiedStructural,
            Self.key("addsLargeNumbers()"): .modifiedInput,
            Self.key("newName()"): .supportAffected,
            Self.key("goesAway()"): .dropped,
            Self.key("subtracts()"): .new,
            Self.key("getsDisabled()"): .silenced,
            Self.key("untouched()"): .supportAffected,
            Self.key("stays()", suite: "OtherTests", module: "OtherTests"): .unchanged,
        ])
        #expect(result.rows.map(\.key) == result.rows.map(\.key).sorted())
    }

    @Test("Loosening == to <= is Modified-assertive, looser (D12)")
    func loosened() throws {
        let (result, fixture) = try Self.classify()
        defer { fixture.remove() }
        let row = try #require(result.rows.first { $0.key == Self.key("addsSmallNumbers()") })
        #expect(row.direction == .looser)
        #expect(!row.reasons.isEmpty)
    }

    @Test("A body-identical rename is matched, not dropped and new (D1)")
    func rename() throws {
        let (result, fixture) = try Self.classify()
        defer { fixture.remove() }
        let row = try #require(result.rows.first { $0.key == Self.key("newName()") })
        #expect(row.match?.method == .identicalBody)
        #expect(row.baseKey == Self.key("oldName()"))
        #expect(row.headKey == Self.key("newName()"))
        #expect(!result.rows.contains { $0.key == Self.key("oldName()") })
        #expect(result.disclosures.contains { line in
            let lowered = line.lowercased()
            return lowered.contains("identical") || lowered.contains("rename")
        })
    }

    @Test("Adding .disabled is Silenced, over the helper change (D3, D4)")
    func silenced() throws {
        let (result, fixture) = try Self.classify()
        defer { fixture.remove() }
        let row = try #require(result.rows.first { $0.key == Self.key("getsDisabled()") })
        #expect(row.silenceMarkers.contains("disabled"))
    }

    @Test("A private helper edit marks the target's other tests Support-affected, not other targets (D9)")
    func supportAffected() throws {
        let (result, fixture) = try Self.classify()
        defer { fixture.remove() }
        let helper = SupportCause(kind: .helper, path: "Tests/LibTests/Helpers.swift")
        let untouched = try #require(result.rows.first { $0.key == Self.key("untouched()") })
        #expect(untouched.supportCauses.contains(helper))
        let renamed = try #require(result.rows.first { $0.key == Self.key("newName()") })
        #expect(renamed.supportCauses.contains(helper))
        let other = try #require(result.rows.first { $0.key.module == "OtherTests" })
        #expect(other.supportCauses.isEmpty)
    }

    @Test("Changed paths are package-relative, classed, and exclude paths outside the package (IN-6)")
    func changedPaths() throws {
        let (result, fixture) = try Self.classify()
        defer { fixture.remove() }
        #expect(result.changedPaths == [
            ChangedPath(path: "README.md", change: .modified, pathClass: .other, module: nil),
            ChangedPath(path: "Tests/LibTests/Helpers.swift", change: .modified, pathClass: .test, module: "LibTests"),
            ChangedPath(
                path: "Tests/LibTests/MathTests.swift",
                change: .modified,
                pathClass: .test,
                module: "LibTests"
            ),
        ])
        #expect(result.warnings.contains { $0.contains("README.md") })
    }

    @Test("No key collides, so no row is location-dependent (ID-3)")
    func noCollisions() throws {
        let (result, fixture) = try Self.classify()
        defer { fixture.remove() }
        #expect(Set(result.rows.map(\.key)).count == result.rows.count)
        #expect(!result.rows.contains { $0.flags.contains(.locationDependent) })
        #expect(result.rows.allSatisfy { $0.key.tieBreakerFile == nil })
    }

    @Test("The rendered report carries no deny-listed wording and is stable (FI-9, NFR-1)")
    func rendered() throws {
        let (result, fixture) = try Self.classify()
        defer { fixture.remove() }
        let header = ClassificationHeader(
            base: "base",
            baseSelection: "given: base",
            head: "head",
            headSelection: "HEAD",
            packagePath: Self.prefix,
            toolVersion: "test"
        )
        let text = ClassificationRenderer.text(result: result, header: header, all: true)
        #expect(DenyList.violations(in: text).isEmpty)
        let firstJSON = try ClassificationRenderer.json(result: result, header: header)
        let secondJSON = try ClassificationRenderer.json(result: result, header: header)
        #expect(firstJSON == secondJSON)
    }

    // MARK: - D19, D20, D23 (these depend on the inventory honouring the layout)

    private static func classifyKit() throws -> (ClassificationResult, PackageRepositoryFixture) {
        let fixture = try PackageRepositoryFixture()
        try fixture.write("Kit/Package.swift", KitPackage.manifest)
        try fixture.write("Kit/Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("Kit/Sources/TestKit/Kit.swift", KitPackage.testKit(3))
        try fixture.write("Kit/Tests/RootTests.swift", KitPackage.rootTests)
        try fixture.write("Kit/Tests/Nested/NestedTests.swift", KitPackage.nestedTests)
        try fixture.write("Kit/Tests/Fixtures/FixtureTests.swift", KitPackage.fixtureTests)
        try fixture.write("Kit/Shared/SharedTests.swift", KitPackage.sharedTests("=="))
        try fixture.symlink("Kit/Tests/SharedTests.swift", to: "../Shared/SharedTests.swift")
        let base = try fixture.commit("base")

        try fixture.write("Kit/Sources/TestKit/Kit.swift", KitPackage.testKit(4))
        try fixture.write("Kit/Tests/Fixtures/FixtureTests.swift", KitPackage.fixtureTests + "\n// edited")
        try fixture.write("Kit/Shared/SharedTests.swift", KitPackage.sharedTests("<="))
        let head = try fixture.commit("head")

        let result = try SwiftClassification.classify(
            repository: fixture.repository,
            base: base,
            head: head,
            packagePrefix: "Kit"
        )
        return (result, fixture)
    }

    @Test("D19: a test target at path: \"Tests\" owns files directly under Tests/, under the target's module")
    func manifestTestTarget() throws {
        let (result, fixture) = try Self.classifyKit()
        defer { fixture.remove() }
        let keys = Set(result.rows.map(\.key))
        #expect(keys == [
            TestKey(module: "KitTests", suitePath: ["NestedTests"], name: "nested()"),
            TestKey(module: "KitTests", suitePath: ["RootTests"], name: "root()"),
            TestKey(module: "KitTests", suitePath: ["SharedTests"], name: "shared()"),
        ])
        #expect(result.disclosures.contains("targets read from Package.swift without running it (D19)"))
    }

    @Test("D19: files under an exclude: path inside a test target are never inventoried; they are its resources")
    func excludedFixtures() throws {
        let (result, fixture) = try Self.classifyKit()
        defer { fixture.remove() }
        #expect(!result.rows.contains { $0.key.name == "phantom()" })
        let fixturePath = try #require(result.changedPaths.first { $0.path == "Tests/Fixtures/FixtureTests.swift" })
        // D19 (revised): resource/snapshot of the test target, so a change marks it (D10).
        #expect(fixturePath.pathClass == .resourceOrSnapshot)
        #expect(fixturePath.module == "KitTests")
        let row = try #require(result.rows.first { $0.key.name == "root()" })
        #expect(row.supportCauses.contains(SupportCause(kind: .resource, path: "Tests/Fixtures/FixtureTests.swift")))
    }

    @Test("SW-10: a change to a test-support target under Sources/ marks its dependent tests Support-affected")
    func testSupportTarget() throws {
        let (result, fixture) = try Self.classifyKit()
        defer { fixture.remove() }
        let kitPath = try #require(result.changedPaths.first { $0.path == "Sources/TestKit/Kit.swift" })
        #expect(kitPath.pathClass == .testSupport)
        #expect(kitPath.dependentTestModules == ["KitTests"])
        let cause = SupportCause(kind: .helper, path: "Sources/TestKit/Kit.swift")
        for name in ["root()", "nested()"] {
            let row = try #require(result.rows.first { $0.key.name == name })
            #expect(row.changeClass == .supportAffected)
            #expect(row.supportCauses.contains(cause))
        }
    }

    @Test("D20: a symlinked test file is inventoried through its link, so an edit to its target is seen")
    func symlinkedTest() throws {
        let (result, fixture) = try Self.classifyKit()
        defer { fixture.remove() }
        let row = try #require(result.rows.first { $0.key.name == "shared()" })
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.direction == .looser)
        #expect(row.file == "Tests/SharedTests.swift")
    }

    @Test("D23: no Package.swift at the package path in either revision is an error")
    func missingManifestEndToEnd() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("NotAPackage/Tests/LibTests/MathTests.swift", CalcPackage.baseMathTests)
        let base = try fixture.commit("base")
        try fixture.write("NotAPackage/Tests/LibTests/MathTests.swift", CalcPackage.headMathTests)
        let head = try fixture.commit("head")

        let error = #expect(throws: MissingManifestError.self) {
            try SwiftClassification.classify(
                repository: fixture.repository,
                base: base,
                head: head,
                packagePrefix: "NotAPackage"
            )
        }
        #expect(error?.description == "no Package.swift at NotAPackage in base or head (D23)")
    }
}
