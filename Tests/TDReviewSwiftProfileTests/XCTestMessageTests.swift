@testable import TDReviewSwiftProfile
import Testing

/// E152: which of the lines after an XCTest failure are its message.
@Suite("Where an XCTest message ends")
struct XCTestMessageTests {
    private static let log = "2027-01-01 21:51:51.539 xctest[33283:89765922] total is 4"

    private static func rest(_ message: String, _ lines: [String]) -> [String] {
        XCTestMessage.rest(of: ConsoleIndex.Issue(path: "T.swift", line: 1, message: message, continuation: lines))
    }

    @Test("What is printed after a message that ends in its value is not part of it", arguments: [
        #"XCTAssertEqual failed: ("3") is not equal to ("2")"#, #"XCTAssertNil failed: "3""#, "XCTAssertTrue failed",
        #"XCTUnwrap failed: expected non-nil value of type "Int""#,
        #"XCTAssertEqual failed: ("3") is not equal to ("2") - "#,
        "XCTAssertThrowsError failed: did not throw an error", "XCTAssertTrue failed - ",
    ])
    func complete(message: String) {
        #expect(Self.rest(message, ["printed", Self.log]).isEmpty)
    }

    @Test("A value or a text of more than one line is, and a log line never")
    func open() {
        #expect(
            Self.rest(#"XCTAssertEqual failed: ("a"#, [#"b") is not equal to ("a"#, #"c")"#, "printed"])
                == [#"b") is not equal to ("a"#, #"c")"#]
        )
        #expect(Self.rest(#"XCTAssertNil failed: "a"#, [#"b""#, "printed"]) == [#"b""#])
        #expect(Self.rest("failed - Snapshot differs", ["@@ -1 +1 @@", "-a", Self.log, "+b"]) == ["@@ -1 +1 @@", "-a"])
        #expect(
            Self.rest(#"XCTAssertEqual failed: ("3") is not equal to ("2") - the total"#, ["of both", Self.log])
                == ["of both"]
        )
    }
}
