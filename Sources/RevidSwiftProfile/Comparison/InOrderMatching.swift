/// D12: the longest matching of two lists that keeps both orders. `difference(from:)` finds one too, but of several
/// equally long ones it takes any; here the one whose offsets differ least wins, so that of two equal bindings the one
/// in the same place is kept.
enum InOrderMatching {
    private struct Score {
        var count = 0
        var shift = 0

        func isBetter(than other: Self) -> Bool {
            count != other.count ? count > other.count : shift < other.shift
        }
    }

    /// Old offset → new offset, for `old` and `new` elements of which `matches(oldOffset, newOffset)` pair.
    static func pairs(_ old: Int, _ new: Int, matches: (Int, Int) -> Bool) -> [Int: Int] {
        // The best score for the elements from each pair of offsets on, and whether it pairs those two.
        var best = Array(repeating: Array(repeating: Score(), count: new + 1), count: old + 1)
        var takes = Array(repeating: Array(repeating: false, count: new), count: old)
        for row in (0..<old).reversed() {
            for column in (0..<new).reversed() {
                let (right, down) = (best[row][column + 1], best[row + 1][column])
                best[row][column] = right.isBetter(than: down) ? right : down
                guard matches(row, column) else {
                    continue
                }
                let next = best[row + 1][column + 1]
                let taken = Score(count: next.count + 1, shift: next.shift + abs(row - column))
                if !best[row][column].isBetter(than: taken) {
                    best[row][column] = taken
                    takes[row][column] = true
                }
            }
        }
        var pairs: [Int: Int] = [:]
        var (row, column) = (0, 0)
        while row < old, column < new {
            if takes[row][column] {
                pairs[row] = column
                (row, column) = (row + 1, column + 1)
            } else if best[row][column + 1].isBetter(than: best[row + 1][column]) {
                column += 1
            } else {
                row += 1
            }
        }
        return pairs
    }
}
