import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Inventory entry fields (ID-1, ID-4, D8, D15, D16)")
struct InventoryEntryFieldsTests {
    @Test("isEmptyBody: no tokens between the braces; comments do not count")
    func emptyBody() throws {
        #expect(try BodyFixture.entry("@Test func t() {}").isEmptyBody)
        #expect(try BodyFixture.entry("@Test func t() {\n  // nothing yet\n}").isEmptyBody)
        #expect(try !BodyFixture.entry("@Test func t() { _ = 1 }").isEmptyBody)
    }

    @Test("Traits: display name and arguments: excluded, display text kept")
    func traits() throws {
        let entry = try BodyFixture.entry("""
        @Test("Name", .tags(.ledger),   .timeLimit(.minutes(1)), arguments: [1]) func t(value: Int) {}
        """)
        #expect(entry.traits == [".tags(.ledger)", ".timeLimit(.minutes(1))"])
    }

    @Test("D8: one array literal gives its count and element texts")
    func singleArray() throws {
        let entry = try BodyFixture.entry(#"@Test(arguments: [1, -2, "three"]) func t(value: Any) {}"#)
        let arguments = try #require(entry.arguments)
        #expect(arguments.text == #"[ 1 , - 2 , " three " ]"#)
        #expect(arguments.caseCount == 3)
        // Revised D12: `arguments:` are canonical, element texts included.
        #expect(arguments.caseValues == ["1", "- 2", #"" three ""#])
        #expect(entry.isParameterized)
    }

    @Test("D8: several array literals give the product, without case values")
    func product() throws {
        let entry = try BodyFixture.entry(#"@Test(arguments: [1, 2, 3], ["a", "b"]) func t(n: Int, s: String) {}"#)
        let arguments = try #require(entry.arguments)
        #expect(arguments.caseCount == 6)
        #expect(arguments.caseValues == nil)
        #expect(arguments.text == #"[ 1 , 2 , 3 ] , [ " a " , " b " ]"#)
    }

    @Test("Finding 7: a case-count product that overflows Int is not static, and never traps")
    func overflowingProduct() throws {
        let collections = Array(repeating: "[1, 2, 3, 4, 5, 6, 7, 8, 9]", count: 20).joined(separator: ", ")
        let parameters = (0..<20).map { "a\($0): Int" }.joined(separator: ", ")
        let entry = try BodyFixture.entry("@Test(arguments: \(collections)) func f(\(parameters)) {}")
        let arguments = try #require(entry.arguments)
        #expect(arguments.caseCount == nil)
    }

    @Test("D8: zip of two array literals gives the minimum")
    func zipped() throws {
        let entry = try BodyFixture.entry("@Test(arguments: zip([1, 2, 3], [4, 5])) func t(a: Int, b: Int) {}")
        let arguments = try #require(entry.arguments)
        #expect(arguments.caseCount == 2)
        #expect(arguments.caseValues == nil)
    }

    @Test(
        "D8: anything that is not an array literal has no static count",
        arguments: [
            "@Test(arguments: Fixtures.all) func t(value: Int) {}",
            "@Test(arguments: 1...3) func t(value: Int) {}",
            "@Test(arguments: [1, 2], Fixtures.all) func t(a: Int, b: Int) {}",
            "@Test(arguments: zip([1, 2], names)) func t(a: Int, b: String) {}",
        ]
    )
    func notStatic(source: String) throws {
        let arguments = try #require(try BodyFixture.entry(source).arguments)
        #expect(arguments.caseCount == nil)
        #expect(arguments.caseValues == nil)
        #expect(!arguments.text.isEmpty)
    }

    @Test("A test without arguments: is not parameterised")
    func notParameterised() throws {
        #expect(try BodyFixture.entry("@Test(.tags(.x)) func t() {}").arguments == nil)
    }

    @Test("D15: config-dependent inside #if, with #if in the body, or with @available")
    func configDependent() throws {
        let entries = BodyFixture.entries("""
        #if os(macOS)
        @Test func insideIf() {}
        #endif
        @Test func ifInBody() {
            #if DEBUG
            #expect(debugOnly())
            #endif
        }
        @available(macOS 15, *)
        @Test func available() {}
        @available(macOS 15, *)
        struct GuardedTests {
            @Test func inAvailableType() {}
        }
        @Test func plain() { #expect(true) }
        """)
        let flagged = entries.filter { $0.flags.contains(.configDependent) }.map(\.key.name)
        #expect(flagged == ["insideIf()", "ifInBody()", "available()", "inAvailableType()"])
    }

    @Test("D16: randomised-inputs when the body calls propertyCheck")
    func randomisedInputs() throws {
        let checked = try BodyFixture.swiftTesting(
            "try await propertyCheck(count: 50) { value in #expect(value >= 0) }"
        )
        #expect(checked.flags == [.randomisedInputs])
        #expect(checked.body.trialBudgets == [50])

        let plain = try BodyFixture.swiftTesting("#expect(check(1))")
        #expect(!plain.flags.contains(.randomisedInputs))
        #expect(plain.body.trialBudgets.isEmpty)
    }

    @Test("XCTest methods get body facts too")
    func xctestFacts() throws {
        let entry = try BodyFixture.xctest("XCTAssertEqual(total, 3)")
        #expect(entry.framework == "xctest")
        #expect(entry.body.assertions.map(\.relation) == ["=="])
        #expect(!entry.isEmptyBody)
    }
}
