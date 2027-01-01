@testable import TDReviewCore
import Testing

/// NFR-14's building blocks (E56).
@Suite("RP-4: Markdown escaping")
struct MarkdownTextTests {
    @Test("A code span's fence outruns the backticks inside, and pads an edge backtick or edge spaces")
    func codeSpan() {
        #expect(MarkdownText.code("a") == "`a`")
        #expect(MarkdownText.code("a`b") == "``a`b``")
        #expect(MarkdownText.code("a``b`c") == "```a``b`c```")
        #expect(MarkdownText.code("`a") == "`` `a ``")
        #expect(MarkdownText.code(" a ") == "`  a  `")
        #expect(MarkdownText.code("a\nb\r\nc") == "`a b c`")
        #expect(MarkdownText.code("") == "` `")
    }

    @Test("E143: a backtick with a combining mark is a backtick, and a bidirectional control can be seen")
    func codeSpanOfHostileText() {
        #expect(MarkdownText.code("a`\u{301}<b>`\u{301}") == "``a`\u{301}<b>`\u{301}``")
        #expect(MarkdownText.code("`\u{301}b") == "`` `\u{301}b ``")
        #expect(MarkdownText.code("b\u{202E}cba") == "`b\\u{202e}cba`")
    }

    @Test("A fence outruns every backtick run inside it, so no line closes it early")
    func fence() {
        #expect(MarkdownText.fenced(["a"]) == ["```text", "a", "```"])
        #expect(MarkdownText.fenced(["```", "x````y"]) == ["`````text", "```", "x````y", "`````"])
    }

    @Test("Prose escapes what Markdown and HTML act on; cells escape pipes; HTML gets entities")
    func prose() {
        let escaped = ##"\*a\* \_b\_ \[c\] \<d\> \& \#e \`f\` \~g\~ \!h \\"##
        #expect(MarkdownText.prose("*a* _b_ [c] <d> & #e `f` ~g~ !h \\") == escaped)
        #expect(MarkdownText.prose("FAIL@A (x) · y") == "FAIL@A (x) · y")
        #expect(MarkdownText.cell("`a|b` | c") == #"`a\|b` \| c"#)
        #expect(MarkdownText.html("<a href=\"x\">&</a>") == "&lt;a href=&quot;x&quot;&gt;&amp;&lt;/a&gt;")
    }

    @Test("A rule text's backtick quotes become code spans; an unpaired backtick stays prose")
    func ruleText() {
        #expect(MarkdownText.ruleText("a `b*c` d_e") == "a `b*c` d\\_e")
        #expect(MarkdownText.ruleText("a `b") == "a \\`b")
    }

    @Test("Hard breaks end every line but the last with a backslash")
    func hardBreaks() {
        #expect(MarkdownText.hardBreaks(["a", "b", "c"]) == ["a\\", "b\\", "c"])
    }
}
