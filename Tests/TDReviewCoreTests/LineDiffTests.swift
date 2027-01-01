import TDReviewCore
import Testing

/// CL-7, E44: the in-process Myers line diff.
@Suite("Line diff: Myers O(ND), deletions first (CL-7, E44)")
struct LineDiffTests {
    /// Ten pairs with one shortest edit script each (distinct lines, no transpositions).
    static let unambiguousPairs: [(old: [String], new: [String])] = [
        (["a", "b", "c", "d", "e"], ["a", "b", "X", "d", "e"]),
        (["a", "b", "c", "d"], ["a", "b", "X", "Y", "Z", "c", "d"]),
        (["a", "b", "c", "d", "e", "f"], ["a", "e", "f"]),
        (Array("abcdefghijkl").map(String.init), Array("aXcdefghijYl").map(String.init)),
        (["a", "b", "c"], ["X", "b", "c"]),
        (["a", "b", "c"], ["a", "b", "X"]),
        ([], ["X", "Y", "Z"]),
        (["a", "b", "c"], []),
        (["a", "b", "c", "d"], ["X", "a", "b", "c"]),
        (Array("abcdefghij").map(String.init), Array("aXYZdefgWhij").map(String.init)),
    ]

    @Test("Changed-line sets match git diff --diff-algorithm=myers on ten unambiguous pairs")
    func matchesGit() {
        for pair in Self.unambiguousPairs {
            let mine = Self.changedLines(LineDiff.edits(old: pair.old, new: pair.new))
            guard let git = GitDiffOracle.changedLines(old: Self.text(pair.old), new: Self.text(pair.new)) else {
                // No git on this machine: the shortest-script property test still covers the diff.
                return
            }
            #expect(mine == git, "\(pair.old) → \(pair.new)")
        }
    }

    @Test("Every script is a valid shortest edit script with deletions before insertions in each run")
    func shortestScripts() {
        var generator = SplitMix64(seed: 44)
        for round in 0..<500 {
            let longest = round < 400 ? 12 : 90
            let old = Self.randomLines(upTo: longest, using: &generator)
            let new = Self.randomLines(upTo: longest, using: &generator)
            let edits = LineDiff.edits(old: old, new: new)
            #expect(edits.filter { $0.kind != .insert }.map { old[$0.oldLine - 1] } == old)
            #expect(edits.filter { $0.kind != .delete }.map { new[$0.newLine - 1] } == new)
            #expect(edits.filter { $0.kind == .equal }.allSatisfy { old[$0.oldLine - 1] == new[$0.newLine - 1] })
            #expect(edits.count { $0.kind != .equal } == old.count + new.count - 2 * Self.lcs(old, new))
            for (first, second) in zip(edits, edits.dropFirst()) {
                #expect(!(first.kind == .insert && second.kind == .delete))
            }
        }
    }

    @Test("Lines split at line feeds; a final line feed starts no empty line; carriage returns stay")
    func lineSplitting() {
        #expect(LineDiff.lines(of: "").isEmpty)
        #expect(LineDiff.lines(of: "a\nb\n") == ["a", "b"])
        #expect(LineDiff.lines(of: "a\nb") == ["a", "b"])
        #expect(LineDiff.lines(of: "a\r\n\nb\n") == ["a\r", "", "b"])
    }

    @Test("Changes six unchanged lines apart join one hunk; seven apart give two")
    func mergeGap() {
        let old = (1...20).map { "line \($0)" }
        var sixApart = old
        sixApart[0] = "changed 1"
        sixApart[7] = "changed 8"
        let joined = LineDiff.hunks(LineDiff.edits(old: old, new: sixApart))
        #expect(joined.count == 1)
        #expect(joined.first?.addedLines == [LineSpan(start: 1, end: 1), LineSpan(start: 8, end: 8)])
        #expect(joined.first?.id(path: "F.swift") == HunkID(path: "F.swift", start: 1, end: 8))
        // E87: each run placed on both sides, so the unchanged lines between them pair up.
        #expect(joined.first?.runs == [
            LineRun(oldBefore: 0, newBefore: 0, deletedCount: 1, addedCount: 1),
            LineRun(oldBefore: 7, newBefore: 7, deletedCount: 1, addedCount: 1),
        ])

        var sevenApart = old
        sevenApart[0] = "changed 1"
        sevenApart[8] = "changed 9"
        let split = LineDiff.hunks(LineDiff.edits(old: old, new: sevenApart))
        #expect(split.map { $0.id(path: "F.swift").description } == ["F.swift:1-1", "F.swift:9-9"])
        #expect(LineDiff.hunks(LineDiff.edits(old: old, new: sevenApart), mergeGap: 7).count == 1)
    }

    @Test("A pure insertion records its insertion point; a pure deletion is named by its pre-image")
    func insertionAndDeletion() throws {
        let inserted = LineDiff.hunks(LineDiff.edits(old: ["a", "b", "c"], new: ["a", "b", "X", "Y", "c"]))
        let insertion = try #require(inserted.first)
        #expect(insertion.preImage == nil)
        #expect(insertion.postImage == LineSpan(start: 3, end: 4))
        #expect(insertion.oldInsertionPoints == [2])
        #expect(insertion.newInsertionPoints.isEmpty)
        #expect(insertion.runs == [LineRun(oldBefore: 2, newBefore: 2, deletedCount: 0, addedCount: 2)])
        #expect(insertion.runs.first?.added == LineSpan(start: 3, end: 4))
        #expect(insertion.runs.first?.deleted == nil)

        let deleted = LineDiff.hunks(LineDiff.edits(old: ["a", "b", "c", "d"], new: ["a", "d"]))
        let deletion = try #require(deleted.first)
        #expect(deletion.id(path: "F.swift") == HunkID(path: "F.swift", start: 2, end: 3, removed: true))
        #expect(deletion.newInsertionPoints == [1])
        #expect(deletion.oldInsertionPoints.isEmpty)
        #expect(deletion.runs.map(\.deleted) == [LineSpan(start: 2, end: 3)])
        #expect(deletion.runs.map(\.newEnd) == [1])
    }

    private static func text(_ lines: [String]) -> String {
        lines.map { $0 + "\n" }.joined()
    }

    private static func changedLines(_ edits: [LineEdit]) -> GitDiffOracle.ChangedLines {
        GitDiffOracle.ChangedLines(
            deleted: edits.filter { $0.kind == .delete }.map(\.oldLine),
            added: edits.filter { $0.kind == .insert }.map(\.newLine)
        )
    }

    private static func randomLines(upTo longest: Int, using generator: inout SplitMix64) -> [String] {
        let count = Int.random(in: 0...longest, using: &generator)
        return (0..<count).map { _ in ["a", "b", "c", "d"][Int.random(in: 0..<4, using: &generator)] }
    }

    /// The longest common subsequence's length, by dynamic programming.
    private static func lcs(_ old: [String], _ new: [String]) -> Int {
        var table = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        for row in 0..<old.count {
            for column in 0..<new.count {
                table[row + 1][column + 1] = old[row] == new[column]
                    ? table[row][column] + 1
                    : max(table[row][column + 1], table[row + 1][column])
            }
        }
        return table[old.count][new.count]
    }
}
