import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E143 (#83): how the values in an edit's reasons are spelled, and which cases they name.
@Suite("E143: values and cases in an edit's reasons")
struct EditReasonsTests {
    @Test("A value reads as it is usually written", arguments: [
        ("150", "150"), ("- 5", "-5"), ("\" a \"", "\"a\""), ("\"  \"", "\"\""), ("\" a b \"", "\"a b\""),
        ("\"  a  \"", "\" a \""), ("\" #1 ( x ) , \"", "\"#1 ( x ) ,\""),
        ("\" say \\\"hi\\\" \\\\ \"", "\"say \\\"hi\\\" \\\\\""),
        ("( 200 , \" a \" , - 1 )", "(200, \"a\", -1)"), ("[ 1 , 2 ]", "[1, 2]"), ("[ 1 : \" x \" ]", "[1: \"x\"]"),
        ("Price ( amount : 5 ) . doubled", "Price(amount: 5).doubled"), ("( . low , 3 )", "(.low, 3)"),
        ("a - 1", "a - 1"), ("1 ... 3", "1 ... 3"),
        // Where these strings end isn't plain, so they stay.
        ("\" a \\ ( x ) \"", "\" a \\ ( x ) \""), ("# \" a\"b \" #", "# \" a\"b \" #"), ("\" a", "\" a"),
        ("/ id=\"a\" /", "/ id=\"a\" /"), ("\"\"\" a \"\"\"", "\"\"\" a \"\"\""),
    ])
    func spelling(tokens: String, text: String) {
        #expect(SpelledValue.of(tokens) == text)
    }

    @Test("What only looks like an interpolation or a raw string is a plain string", arguments: [
        ("\" C# \"", "\"C#\""), ("\" C:\\\\ (x86) \"", "\"C:\\\\ (x86)\""), ("[ 3 ] as [ Int ]", "[3] as [Int]"),
    ])
    func plain(tokens: String, text: String) {
        #expect(SpelledValue.of(tokens) == text)
    }

    @Test("A character that can't be seen is an escape; an emoji made of several stays")
    func unseen() {
        #expect(SpelledValue.of("\" 1\u{A0}234 \"") == "\"1\\u{a0}234\"")
        #expect(SpelledValue.of("\" a\u{200B}b\u{202E} \"") == "\"a\\u{200b}b\\u{202e}\"")
        #expect(SpelledValue.of("\" 👩‍👧 é \"") == "\"👩‍👧 é\"")
    }

    private static func reasons(_ old: String, _ new: String, body: String = "#expect(load(n))") throws -> [String] {
        func source(_ arguments: String) -> String {
            "import Testing\n@Test(arguments: \(arguments)) func loads(n: Int) { \(body) }\n"
        }
        let result = RevisionPairFixture.classifyFile("Tests/AppTests/T.swift", base: source(old), head: source(new))
        return try #require(result.rows.first).reasons
    }

    @Test("Exchanged cases show both values; else the cases that went and came, at most three of each")
    func cases() throws {
        #expect(try Self.reasons("[1, 2]", "[1, 3]") == ["arguments changed", "case 2 → 3"])
        #expect(try Self.reasons("[1, 2, 3]", "[1]") == ["arguments changed", "2 cases removed: 2, 3"])
        #expect(try Self.reasons("[1, 2, 3]", "[1, 8, 9]") == ["arguments changed", "case 2 → 8", "case 3 → 9"])
        #expect(try Self.reasons("[1, 2, 3, 4, 5, 6]", "[1, 9]") == [
            "arguments changed", "5 cases removed: 2, 3, 4 and 2 more", "1 case added: 9",
        ])
        #expect(try Self.reasons("1...3", "1...2") == ["arguments changed"])
    }

    @Test("An edit that only adds or reorders cases keeps its one reason")
    func addedOnly() throws {
        #expect(try Self.reasons("[1]", "[1, 2]") == ["cases added"])
        #expect(try Self.reasons("[1, 2]", "[2, 1]") == ["cases reordered"])
    }
}
