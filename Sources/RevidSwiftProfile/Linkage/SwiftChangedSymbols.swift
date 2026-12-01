import RevidCore

/// §11.1 `changed_symbols` (CL-7, E44): the symbols a hunk's changed lines sit in, per side.
///
/// Each deleted line maps to the innermost base declaration holding it and each added line to
/// the innermost head declaration; a run of changes that deletes nothing maps on the base side
/// through its insertion point, one that inserts nothing on the head side likewise
/// (``SwiftDeclarationIndex/innermost(aroundInsertionAfter:)``). A line between members maps to
/// the type; a file-scope line to nothing, so it never links statically.
enum SwiftChangedSymbols {
    /// The hunk's symbols; a side with no index (an added file's base, a deleted file's head, a
    /// file that is not Swift) has none.
    static func symbols(
        of hunk: LineHunk,
        base: SwiftDeclarationIndex?,
        head: SwiftDeclarationIndex?
    ) -> HunkSymbols {
        HunkSymbols(
            base: base.map { side($0, lines: hunk.deletedLines, insertionPoints: hunk.oldInsertionPoints) } ?? [],
            head: head.map { side($0, lines: hunk.addedLines, insertionPoints: hunk.newInsertionPoints) } ?? []
        )
    }

    private static func side(
        _ index: SwiftDeclarationIndex,
        lines: [LineSpan],
        insertionPoints: [Int]
    ) -> [ChangedSymbol] {
        var symbols: Set<ChangedSymbol> = []
        for span in lines {
            for line in span.start...span.end {
                symbols.formUnion(index.innermost(containing: line).map(\.symbol))
            }
        }
        for point in insertionPoints {
            symbols.formUnion(index.innermost(aroundInsertionAfter: point).map(\.symbol))
        }
        return symbols.sorted()
    }
}
