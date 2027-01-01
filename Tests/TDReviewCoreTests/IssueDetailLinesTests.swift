@testable import TDReviewCore
import Testing

/// E152: what stands below a failure's message. The details are as swift-testing 6.4 and XCTest write them.
@Suite("Values and texts below a failure's message")
struct IssueDetailLinesTests {
    private func lines(_ message: String, _ details: [String]) -> [String] {
        IssueDetailLines.lines(IssueEvidence(location: nil, message: message, details: details))
    }

    @Test("The value the code gave is shown, and the line that repeats the check isn't")
    func value() {
        let given = lines("Expectation failed: total([2, 2]) == 4", ["total([2, 2]) == 4 → false", "total([2, 2]) → 5"])
        #expect(given == ["total([2, 2]) → 5"])
    }

    @Test("The author's text comes first, whole, also with an arrow in it")
    func authorText() {
        #expect(
            lines("Expectation failed: isOpen", ["must be open → always", "isOpen → false"])
                == ["must be open → always"]
        )
        #expect(
            lines("Expectation failed: total == 4", ["four expected", "total == 4 → false", "total → 5"])
                == ["four expected", "total → 5"]
        )
        #expect(lines("Issue recorded", ["total was wrong"]) == ["total was wrong"])
        #expect(lines("Confirmation was confirmed 0 times, but expected to be confirmed 1 time", ["it is called"])
            == ["it is called"])
    }

    @Test("A structured value is shown whole, and its members aren't listed again")
    func members() {
        let given = lines("Expectation failed: given == expected", [
            "given == expected → false", "given → Point(first: 22, second: 2)", "first → 22", "second → 2",
            "expected → Point(first: 20, second: 2)", "first → 20", "second → 2",
        ])
        #expect(given == ["given → Point(first: 22, second: 2)", "expected → Point(first: 20, second: 2)"])
    }

    @Test("A name that the check has only as a label, as a member or in a longer name isn't a part of it")
    func names() {
        let check = #"receipt(2) == Receipt(lines: ["a"], total: 20)"#
        #expect(
            lines("Expectation failed: \(check)", [
                "\(check) → false", "receipt(2) → Receipt(lines: [], total: 22)", "lines → []", "total → 22",
            ]) == ["receipt(2) → Receipt(lines: [], total: 22)"]
        )
        #expect(
            lines("Expectation failed: !items.isEmpty", [
                "!items.isEmpty → false", "items.isEmpty → true", "items → []", "isEmpty → true", "item → 1",
            ]) == ["items.isEmpty → true", "items → []"]
        )
    }

    @Test("A required value that is missing is shown, and a part without a value isn't")
    func required() {
        #expect(lines(#"Expectation failed: find("a")"#, [#"find("a") → nil"#, #""a" → ()"#]) == [#"find("a") → nil"#])
        #expect(
            lines("Expectation failed: isOpen && isPaid", [
                "isOpen && isPaid → false", "isOpen → false", "isPaid → <not evaluated>",
            ]) == ["isOpen → false"]
        )
    }

    @Test("A check for an error, which the message puts in words, adds only what it caught")
    func errors() {
        #expect(lines("Expectation failed: an error was expected but none was thrown", [
            "(any Error).self → false", "(any Error) → <not evaluated>", "self → <not evaluated>",
        ]).isEmpty)
        let other = #"Expectation failed: expected error ".one" of type Bad, but ".two" of type Bad was thrown instead"#
        #expect(
            lines(other, [
                "the card is declined", "Bad.one → .two", "Bad → <not evaluated>", "one → <not evaluated>",
            ]) == ["the card is declined", "Bad.one → .two"]
        )
    }

    @Test("An expression with an arrow in it still gets its value")
    func arrowInExpression() {
        let check = #"text(2) + " → " == expected"#
        #expect(
            lines("Expectation failed: \(check)", [
                "\(check) → false", #"text(2) + " → " → "a → ""#, #"expected → "b""#,
            ])
                == [#"text(2) + " → " → "a → ""#, #"expected → "b""#]
        )
    }

    @Test("An expression over more than one line is joined, and a value keeps one line")
    func lineBreaks() {
        let check = "text(2)\n        .first == expected"
        #expect(
            lines("Expectation failed: \(check)", ["\(check) → false", "text(2)\n        .first → \"a\nb\""])
                == [#"text(2) .first → "a\nb""#]
        )
    }

    @Test("A text over more than one line keeps its lines, without the empty ones")
    func textLines() {
        #expect(
            lines("Issue recorded", ["Difference: …\n\n  Receipt(\n-\ttotal: 20\n+\ttotal: 22\n  )"])
                == ["Difference: …", "  Receipt(", "-    total: 20", "+    total: 22", "  )"]
        )
        // The rest of an XCTest message.
        #expect(
            lines(#"XCTAssertEqual failed: ("a"#, [#"b") is not equal to ("a"#, #"c") - the text"#, "", "ends here"])
                == [#"b") is not equal to ("a"#, #"c") - the text"#, "ends here"]
        )
    }

    @Test("Long values and long lists are cut, and the report says how much is missing")
    func limits() throws {
        let long = String(repeating: "x", count: 500)
        let given = lines("Expectation failed: text == nil", ["text == nil → false", "text → \"\(long)\""])
        let value = try #require(given.first)
        #expect(value.unicodeScalars.count == IssueDetailLines.lengthLimit)
        #expect(value.hasSuffix("x…"))

        let many = (1...7).map { "line \($0)" }.joined(separator: "\n")
        let shown = lines("Expectation failed: total == 4", [many, "total == 4 → false", "total → 5"])
        #expect(shown == ["line 1", "line 2", "line 3", "… 2 more lines", "line 6", "line 7", "total → 5"])
        let six = (1...6).map { "line \($0)" }.joined(separator: "\n")
        #expect(lines("Issue recorded", [six]).count == 6)

        let names = ["a1", "b1", "c1", "d1", "e1", "f1"]
        let check = names.joined(separator: " + ") + " == 1"
        let values = lines("Expectation failed: \(check)", ["\(check) → false"] + names.map { "\($0) → 2" })
        #expect(values.count == 6 && values.last == "and 1 more line")
    }

    @Test("A long expression leaves room for its value, and two long values start where they begin to differ")
    func longOnes() throws {
        let call = "joined([" + String(repeating: #""a long line", "#, count: 20) + #""end"])"#
        let given = lines("Expectation failed: \(call) == want", ["\(call) == want → false", "\(call) → \"WRONG\""])
        #expect(given.count == 1 && given.first?.hasSuffix(#"… → "WRONG""#) == true)

        let same = String(repeating: "same text, ", count: 30)
        let two = lines("Expectation failed: long == want", [
            "long == want → false", "long → \"\(same)new\"", "want → \"\(same)old\"",
        ])
        #expect(two == ["long → …me text, same text, new\"", "want → …me text, same text, old\""])
    }

    @Test("A member with the name of a variable, or of a word in a text, isn't taken for it")
    func memberNames() {
        let check = #"find("city") == User(name: name, city: city)"#
        let given = lines("Expectation failed: \(check)", [
            "\(check) → false", #"find("city") → User(name: "Ann", city: "Rome")"#, #"name → "Ann""#, #"city → "Rome""#,
            #"User(name: name, city: city) → User(name: "Ann", city: "Oslo")"#, #"name → "Ann""#, #"city → "Oslo""#,
        ])
        #expect(given == [
            #"find("city") → User(name: "Ann", city: "Rome")"#,
            #"User(name: name, city: city) → User(name: "Ann", city: "Oslo")"#,
        ])
        // A colon in a text names no member.
        #expect(
            lines("Expectation failed: text == total", ["text == total → false", #"text → "total: 3""#, "total → 4"])
                == [#"text → "total: 3""#, "total → 4"]
        )
    }

    @Test("Line ends that differ look different, also beside a character that needs quotes")
    func lineEnds() {
        #expect(
            lines("Expectation failed: text == want", ["text == want → false", "text → \"a\r\nb\"", "want → \"a\nb\""])
                == [#"text → "a\r\nb""#, #"want → "a\nb""#]
        )
        #expect(
            lines("Expectation failed: text == nil", ["text == nil → false", "text → a\tb\nc"])
                == [#""text → a\tb\nc""#]
        )
        let marks = lines("Expectation failed: text == nil", [
            "text == nil → false", "text → " + String(repeating: "\u{200F}", count: 300),
        ])
        #expect(marks.allSatisfy { $0.unicodeScalars.count <= IssueDetailLines.lengthLimit })
    }

    @Test("A message that holds two huge values is cut in the middle")
    func message() {
        let long = #"XCTAssertEqual failed: (""# + String(repeating: "x", count: 9_000) + #"") is not equal to ("a")"#
        let shown = IssueDetailLines.message(IssueEvidence(location: nil, message: long))
        #expect(shown.unicodeScalars.count == IssueDetailLines.messageLimit)
        #expect(shown.hasPrefix("XCTAssertEqual failed") && shown.hasSuffix(#"is not equal to ("a")"#))
    }

    @Test("A control character can't reach the terminal")
    func controls() {
        #expect(lines("Issue recorded", ["red \u{1B}[31mtext"]) == [#""red \033[31mtext""#])
        #expect(
            lines("Expectation failed: name == nil", ["name == nil → false", "name → \u{202E}abc"])
                == [#""name → \342\200\256abc""#]
        )
    }

    @Test("TD-Review's own line about the place isn't repeated")
    func declarationNote() {
        #expect(lines("Caught error: Oops()", ["\(IssueEvidence.declarationNote)the runner gave none (NO-2)"]).isEmpty)
    }

    @Test("Only a check that ran has values: a build's details are the compiler's")
    func builds() {
        let issue = IssueEvidence(location: nil, message: "cannot find 'x' in scope", details: ["[#Group]"])
        #expect(MatrixRenderer.detailLines(issue, of: CellResult(outcome: .dncTarget, issues: [issue])).isEmpty)
        #expect(MatrixRenderer.detailLines(issue, of: CellResult(outcome: .dncUnit, issues: [issue])) == ["[#Group]"])
    }
}
