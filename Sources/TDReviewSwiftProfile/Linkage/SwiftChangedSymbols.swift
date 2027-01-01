import TDReviewCore

/// §11.1 `changed_symbols` (CL-7, E44, E87): the symbols a hunk's changed lines sit in, per side.
///
/// Each deleted code line maps to the innermost base declaration holding it and each added code
/// line to the innermost head declaration. A run of changes with no code line on one side but some
/// on the other (a pure insertion or deletion, or code replaced by comments or the reverse) maps on
/// that side through its insertion point (``SwiftDeclarationIndex/innermost(aroundInsertionAfter:)``),
/// as a pure insertion or deletion would. A line between members maps to the type; a file-scope line
/// to nothing, so it never links statically.
///
/// E87: a line is code when it holds part of a token in that revision's parse
/// (``SwiftDeclarationIndex/codeLines``), so a changed line holding only comments or whitespace (a
/// doc comment, a blank line, a line inside a block comment) maps to nothing, and a run with no code
/// line on either side maps nothing: such a change has no behaviour for a test to exercise. A comment
/// delimiter can change whether unchanged lines are code (a `/*` and a `*/` line added around code):
/// an unchanged line that is code on one side only maps on both sides to the innermost declaration
/// holding it there, for the hunks before and after it.
enum SwiftChangedSymbols {
    /// The symbols of each of one file's hunks (in ``LineDiff/hunks(_:mergeGap:)``'s order), in the
    /// same order. A side with no index (an added file's base, a deleted file's head, a file that is
    /// not Swift) has none.
    static func symbols(
        of hunks: [LineHunk],
        base: SwiftDeclarationIndex?,
        head: SwiftDeclarationIndex?
    ) -> [HunkSymbols] {
        var symbols = Accumulator(count: hunks.count)
        for (position, hunk) in hunks.enumerated() {
            for run in hunk.runs {
                let deletedCode = base?.codeLines(in: run.deleted) ?? []
                let addedCode = head?.codeLines(in: run.added) ?? []
                if let base {
                    symbols.add(
                        side(base, code: deletedCode, otherHasCode: !addedCode.isEmpty, point: run.oldBefore),
                        base: true, to: [position]
                    )
                }
                if let head {
                    symbols.add(
                        side(head, code: addedCode, otherHasCode: !deletedCode.isEmpty, point: run.newBefore),
                        base: false, to: [position]
                    )
                }
            }
        }
        if let base, let head {
            addToggledLines(hunks, base: base, head: head, to: &symbols)
        }
        return symbols.result
    }

    /// One run's symbols on one side: its code lines' declarations, or the insertion point's when
    /// it has none and the other side has some.
    private static func side(
        _ index: SwiftDeclarationIndex,
        code: [Int],
        otherHasCode: Bool,
        point: Int
    ) -> [SwiftDeclaration] {
        if code.isEmpty {
            return otherHasCode ? index.innermost(aroundInsertionAfter: point) : []
        }
        return code.flatMap(index.innermost(containing:))
    }

    /// E87: the unchanged lines that are code at one revision only, with the hunks next to them.
    private static func addToggledLines(
        _ hunks: [LineHunk],
        base: SwiftDeclarationIndex,
        head: SwiftDeclarationIndex,
        to symbols: inout Accumulator
    ) {
        let runs = hunks.enumerated().flatMap { position, hunk in hunk.runs.map { (position, $0) } }
        var previous: Int?
        var oldEnd = 0
        var newEnd = 0
        func gap(count: Int, next: Int?) {
            let neighbours = Set([previous, next].compactMap(\.self)).sorted()
            for offset in stride(from: 1, through: count, by: 1) {
                let old = oldEnd + offset
                let new = newEnd + offset
                if base.isTriviaOnly(old) != head.isTriviaOnly(new) {
                    symbols.add(base.innermost(containing: old), base: true, to: neighbours)
                    symbols.add(head.innermost(containing: new), base: false, to: neighbours)
                }
            }
        }
        for (position, run) in runs {
            gap(count: min(run.oldBefore - oldEnd, run.newBefore - newEnd), next: position)
            previous = position
            oldEnd = run.oldEnd
            newEnd = run.newEnd
        }
        // After the last run the two sides keep step to the end; past both last code lines no
        // line can be code on one side only.
        let lastCode = max((base.codeLines.max() ?? 0) - oldEnd, (head.codeLines.max() ?? 0) - newEnd)
        gap(count: lastCode, next: nil)
    }

    /// The symbols gathered per hunk and side.
    private struct Accumulator {
        var base: [Set<ChangedSymbol>]
        var head: [Set<ChangedSymbol>]

        init(count: Int) {
            base = Array(repeating: [], count: count)
            head = base
        }

        /// NFR-1: each side sorted.
        var result: [HunkSymbols] {
            zip(base, head).map { HunkSymbols(base: $0.sorted(), head: $1.sorted()) }
        }

        mutating func add(_ declarations: [SwiftDeclaration], base isBase: Bool, to hunks: [Int]) {
            for hunk in hunks {
                if isBase {
                    base[hunk].formUnion(declarations.map(\.symbol))
                } else {
                    head[hunk].formUnion(declarations.map(\.symbol))
                }
            }
        }
    }
}
