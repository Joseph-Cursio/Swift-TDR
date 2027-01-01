import TDReviewCore
import Testing

/// NZ-1: the message normaliser is language-neutral.
@Suite("NZ-1 message normaliser")
struct MessageNormaliserTests {
    @Test("Relative locations are stripped whatever the source language", arguments: [
        ("expected 3 at Foo.kt:12", "expected 3 at ·"),
        ("foo.py:30:4 boom", "· boom"),
        ("Money.swift:41: XCTAssertEqual failed", "·: XCTAssertEqual failed"),
        ("at /w/Sources/Lib/a.c:7:2 and <run>/x/y", "at · and ·"),
        ("object 0x7ffeefbff5c8   leaked", "object · leaked"),
        ("(\"T.(unknown context at $1083b1784).P()\") is not equal", "(\"T.(unknown context at ·).P()\") is not equal"),
    ])
    func strips(_ message: String, _ expected: String) {
        #expect(MessageNormaliser.normalise(message) == expected)
    }

    @Test("One cause at different lines of a non-Swift file reads alike")
    func sameCause() {
        #expect(MessageNormaliser.normalise("boom at Foo.kt:12") == MessageNormaliser.normalise("boom at Foo.kt:99"))
        #expect(MessageNormaliser.normalise("value 12") != MessageNormaliser.normalise("value 99"))
    }

    @Test("A `$` that is not Swift's address of a private or local type's context keeps its value", arguments: [
        "costs $100", "closure $0 at $1083b1784", "group $1 of the pattern", "unknown context at home",
    ])
    func otherDollars(_ message: String) {
        #expect(MessageNormaliser.normalise(message) == message)
    }
}
