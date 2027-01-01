@testable import TDReviewSwiftProfile
import Testing

/// E129: which edits leave a Swift file's code the same.
@Suite("E129: only comments and spacing differ")
struct SwiftCodeTests {
    struct Edit: Sendable, CustomTestStringConvertible {
        let what: String
        let base: String
        let head: String

        var testDescription: String { what }
    }

    private static let quotes = "\"\"\""

    static let same = [
        Edit(what: "a doc comment's words", base: "/// The sum.\nlet a = 1\n", head: "/// The total.\nlet a = 1\n"),
        Edit(what: "a comment at the end of a line", base: "let a = 1\n", head: "let a = 1 // one\n"),
        Edit(what: "a file header", base: "let a = 1\n", head: "// Copyright\n\nlet a = 1\n"),
        Edit(what: "a comment after the last line", base: "let a = 1", head: "let a = 1\n\n// The end.\n"),
        Edit(
            what: "a block comment between lines", base: "let a = 1\nlet b = 2\n",
            head: "let a = 1\n/* x\n y */\nlet b = 2\n"
        ),
        Edit(what: "a block comment for a space", base: "let a = 1\n", head: "let a =/* one */1\n"),
        Edit(what: "blank lines and indentation", base: "func f() {\n  g()\n}\n", head: "func f() {\n\n    g()\n}\n"),
        Edit(what: "line endings", base: "let a = 1\nlet b = 2\n", head: "let a = 1\r\nlet b = 2\r\n"),
        Edit(what: "a comment in an empty body", base: "func f() {}\n", head: "func f() { /* nothing */ }\n"),
        Edit(what: "a line comment in an empty body", base: "func f() {}\n", head: "func f() {\n  // Nothing.\n}\n"),
        Edit(what: "a comment after an argument", base: "f(a, -b)\n", head: "f(a,-b /* two */)\n"),
        Edit(what: "one element on each line", base: "let a = [1, 2]\n", head: "let a = [\n  1, // one\n  2\n]\n"),
        Edit(what: "a file with no code", base: "// a\n", head: "// b\n"),
        Edit(
            what: "a whole literal's indentation", base: "let a = \(quotes)\n  x\n  \(quotes)\n",
            head: "let a = \(quotes)\n    x\n    \(quotes)\n"
        ),
    ]

    static let different = [
        Edit(what: "a value", base: "let a = 1\n", head: "let a = 2\n"),
        Edit(what: "an import", base: "import A\n", head: "import B\n"),
        Edit(what: "code that becomes a comment", base: "check()\nrun()\n", head: "// check()\nrun()\n"),
        Edit(what: "a comment that becomes code", base: "/*\nrun()\n*/\n", head: "\nrun()\n\n"),
        Edit(what: "delimiters around unchanged lines", base: "a()\nb()\n", head: "/*\na()\n*/\nb()\n"),
        Edit(what: "a space beside an operator", base: "let a = b - c\n", head: "let a = b -c\n"),
        Edit(what: "a line break that ends a statement", base: "return f()\n", head: "return\nf()\n"),
        Edit(what: "a block comment with a line break in it", base: "return f()\n", head: "return /*\n*/ f()\n"),
        Edit(what: "what looks like a comment in a string", base: "let a = \"// x\"\n", head: "let a = \"// y\"\n"),
        Edit(what: "a space in a string", base: "let a = \"x y\"\n", head: "let a = \"x  y\"\n"),
        Edit(
            what: "a comment's marker in a long literal", base: "let a = \(quotes)\n// x\n\(quotes)\n",
            head: "let a = \(quotes)\n// y\n\(quotes)\n"
        ),
        Edit(
            what: "a blank line in a long literal", base: "let a = \(quotes)\nx\ny\n\(quotes)\n",
            head: "let a = \(quotes)\nx\n\ny\n\(quotes)\n"
        ),
        Edit(
            what: "a long literal's text, further in than its end", base: "let a = \(quotes)\n    x\n    \(quotes)\n",
            head: "let a = \(quotes)\n    x\n  \(quotes)\n"
        ),
        Edit(
            what: "a backslash that joins two lines of a literal", base: "let a = \(quotes)\nx \\\ny\n\(quotes)\n",
            head: "let a = \(quotes)\nx \ny\n\(quotes)\n"
        ),
        Edit(what: "two spellings Unicode calls equal", base: "let a = \"\u{E9}\"\n", head: "let a = \"e\u{301}\"\n"),
        Edit(what: "a branch that isn't built", base: "#if X\na()\n#endif\n", head: "#if X\nb()\n#endif\n"),
        Edit(what: "a space before an argument list", base: "f(1)\n", head: "f (1)\n"),
        Edit(what: "a block comment that nothing ends", base: "a()\n", head: "a()\n/* b\n"),
        Edit(what: "a nested comment that nothing ends", base: "a()\n", head: "a()\n/* /* b */\n"),
        Edit(what: "text that is no Swift", base: "let a = 1\n", head: "let a = 1 \u{0}\n"),
    ]

    @Test("A file with a syntax error isn't the same code as any")
    func syntaxError() {
        #expect(!SwiftCode.isSame("let a = (\n", "// a\nlet a = (\n"))
    }

    @Test("The code is the same", arguments: same)
    func isSame(_ edit: Edit) {
        #expect(SwiftCode.isSame(edit.base, edit.head))
        #expect(SwiftCode.isSame(edit.head, edit.base))
    }

    @Test("The code differs", arguments: different)
    func isDifferent(_ edit: Edit) {
        #expect(!SwiftCode.isSame(edit.base, edit.head))
        #expect(!SwiftCode.isSame(edit.head, edit.base))
    }
}
