import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Revised D12 mutation timing, from the seventh round's regression check and end-to-end run: a
/// mutation in a `defer` takes effect at the end of the block holding it (dropped only for the
/// test body), a loop-carried mutation needs a binding declared outside the loop, a `forEach`
/// body carries mutations like a loop, a `try?` in a `defer` is cleanup, and a nested function's
/// parameter is identified by depth and position.
@Suite("Mutation timing, cleanup and nested-function parameters (revised D12)")
struct MutationTimingTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    private static func expectStructural(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        #expect(
            try BodyFixture.compare(base, head, sourceLocation: sourceLocation) == structural,
            "\(base) → \(head)",
            sourceLocation: sourceLocation
        )
    }

    private static func expectChanged(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(base, head, sourceLocation: sourceLocation),
            .changed,
            sourceLocation: sourceLocation
        )
    }

    @Test("Defect 3: a `defer` in a nested block takes effect at that block's end, before later assertions")
    func deferInNestedBlock() throws {
        let deferred = "var x = Machine()\ndo { defer { x.step() }; work() }\n#expect(x.ok)"
        try Self.expectChanged(deferred, "var x = Machine()\ndo { work() }\n#expect(x.ok)")
        try Self.expectStructural(deferred, "var x = Machine()\ndo { work(); x.step() }\n#expect(x.ok)")
    }

    @Test("Defect 3: a `defer` in a loop body acts as a loop-carried mutation")
    func deferInLoopBody() throws {
        let inLoop = "var c = Counter()\nfor _ in xs { defer { c.step() }; #expect(c.ok) }"
        try Self.expectChanged(inLoop, "var c = Counter()\nfor _ in xs { #expect(c.ok) }")
        try Self.expectChanged(inLoop, "var c = Counter()\nfor _ in xs { defer { c.reset() }; #expect(c.ok) }")
        try Self.expectChanged(
            "var c = Counter()\nfor _ in xs { defer { c.step() }; work() }\n#expect(c.ok)",
            "var c = Counter()\nfor _ in xs { work() }\n#expect(c.ok)"
        )
        try Self.expectChanged(
            "var c = Counter()\nwhile more() { defer { c.step() }; #expect(c.ok) }",
            "var c = Counter()\nwhile more() { #expect(c.ok) }"
        )
        try Self.expectStructural(inLoop, "var c = Counter()\nfor _ in xs { #expect(c.ok); c.step() }")
    }

    @Test("Defect 4: a trailing mutation of a binding declared inside the loop is per-iteration")
    func perIterationBinding() throws {
        let pairs: [(String, String)] = [
            (
                "for _ in xs { let c = Counter(); #expect(c.ok) }",
                "for _ in xs { var c = Counter(); #expect(c.ok); c.stop() }"
            ),
            (
                "for _ in xs { var c = Counter(); #expect(c.ok); c.step() }",
                "for _ in xs { var c = Counter(); #expect(c.ok) }"
            ),
            (
                "repeat { var c = Counter(); #expect(c.ok); c.step() } while more()",
                "repeat { var c = Counter(); #expect(c.ok) } while more()"
            ),
            (
                "while more() { var c = Counter(); #expect(c.ok); c.step() }",
                "while more() { var c = Counter(); #expect(c.ok) }"
            ),
            (
                "for _ in xs { for _ in ys { var c = Counter(); #expect(c.ok); c.step() } }",
                "for _ in xs { for _ in ys { var c = Counter(); #expect(c.ok) } }"
            ),
            (
                "for var c in counters { #expect(c.ok); c.step() }",
                "for var c in counters { #expect(c.ok) }"
            ),
        ]
        for (base, head) in pairs {
            try Self.expectStructural(base, head)
        }
        // Declared outside the loop, it is still loop-carried.
        try Self.expectChanged(
            "var c = Counter()\nfor _ in xs { #expect(c.ok); c.step() }",
            "var c = Counter()\nfor _ in xs { #expect(c.ok) }"
        )
    }

    @Test("Defect 9: a `forEach` body carries a later mutation to the next element")
    func forEachLoopCarried() throws {
        let base = "var c = Counter()\nxs.forEach { _ in #expect(c.ok); c.step() }"
        try Self.expectChanged(base, "var c = Counter()\nxs.forEach { _ in #expect(c.ok); c.reset() }")
        try Self.expectChanged(base, "var c = Counter()\nxs.forEach { _ in #expect(c.ok) }")
    }

    @Test("End to end: a cleanup `defer { try? … }` is not a new `try?`")
    func tryOptionalInDefer() throws {
        let head = "let dir = makeDirectory()\n"
            + "defer { try? FileManager.default.removeItem(at: dir) }\n#expect(f(1) == 1)"
        #expect(try BodyFixture.facts(head).tryOptionalCount == 0)
        // `FileManager.default` is a new input literal (D13), so the row is input, not looser.
        let comparison = try BodyFixture.compare("let dir = makeDirectory()\n#expect(f(1) == 1)", head)
        #expect(comparison.kind == .input)
        try Self.expectStructural(
            "let dir = makeDirectory()\n#expect(f(1) == 1)",
            "let dir = makeDirectory()\ndefer { try? remove(dir) }\n#expect(f(1) == 1)"
        )
    }

    @Test("End to end: renaming a nested function's parameter is structural")
    func nestedFunctionParameterRename() throws {
        let assertion = ##"#expect(label(7) == "#7")"##
        try Self.expectStructural(
            ##"func label(_ n: Int) -> String { return "#\(n)" }"## + "\n" + assertion,
            ##"func label(_ number: Int) -> String { return "#\(number)" }"## + "\n" + assertion
        )
        // Using the other parameter is still a change.
        let other = try BodyFixture.compare(
            ##"func label(_ n: Int, _ m: Int) -> String { return "#\(n)" }"## + "\n" + assertion,
            ##"func label(_ n: Int, _ m: Int) -> String { return "#\(m)" }"## + "\n" + assertion
        )
        #expect(other.kind != .structural)
    }
}
