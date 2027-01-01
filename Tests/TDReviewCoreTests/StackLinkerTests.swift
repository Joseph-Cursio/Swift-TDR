import TDReviewCore
import Testing

/// WL-1's `[stack]` acceptance, on synthetic frames (E45: the Swift profile never feeds it).
@Suite("Stack linkage on synthetic frames (WL-1, E45)")
struct StackLinkerTests {
    private static let modified = ProductionHunk(
        id: HunkID(path: "Sources/Ledger/Money.swift", start: 41, end: 58),
        path: "Sources/Ledger/Money.swift",
        module: "Ledger",
        change: .modified,
        spans: HunkSpans(preImage: LineSpan(start: 40, end: 50), postImage: LineSpan(start: 41, end: 58))
    )
    private static let inserted = ProductionHunk(
        id: HunkID(path: "Sources/Ledger/Formatter.swift", start: 88, end: 95),
        path: "Sources/Ledger/Formatter.swift",
        module: "Ledger",
        change: .modified,
        spans: HunkSpans(preImage: nil, postImage: LineSpan(start: 88, end: 95))
    )

    @Test("A head frame inside a hunk's post-image links it [stack]")
    func headFrame() {
        let frames = [
            IssueLocation(path: "Tests/LedgerTests/MoneyTests.swift", line: 12),
            IssueLocation(path: "Sources/Ledger/Money.swift", line: 57, column: 9),
        ]
        let links = StackLinker.links(frames: frames, hunks: [Self.modified, Self.inserted], side: .head)
        #expect(links == [HunkLink(hunk: Self.modified.id, via: .stack, sides: [.head], symbols: [])])
    }

    @Test("A base frame is matched against the pre-image; a pure insertion has none")
    func baseFrame() {
        let frames = [
            IssueLocation(path: "Sources/Ledger/Money.swift", line: 51),
            IssueLocation(path: "Sources/Ledger/Formatter.swift", line: 90),
        ]
        #expect(StackLinker.links(frames: frames, hunks: [Self.modified, Self.inserted], side: .base).isEmpty)
        let inside = [IssueLocation(path: "Sources/Ledger/Money.swift", line: 40)]
        #expect(StackLinker.links(frames: inside, hunks: [Self.modified], side: .base).map(\.via) == [.stack])
    }

    @Test("Frames in other files or outside every hunk give no link")
    func noLink() {
        let frames = [IssueLocation(path: "Sources/Ledger/Exchange.swift", line: 45)]
        #expect(StackLinker.links(frames: frames, hunks: [Self.modified], side: .head).isEmpty)
    }
}
