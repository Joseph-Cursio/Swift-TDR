/// Strings kept once per spelling, sorted, so that a set of them can be handled as ranks: ascending ranks are sorted
/// strings. Swift compares strings by canonical equivalence (`é` as one scalar or two), but a hash reads their bytes,
/// so equal strings of different bytes keep a rank each, side by side.
struct RankedSpellings {
    /// Sorted, equal strings by their bytes.
    let strings: [String]
    /// A string → the ranks of its spellings.
    private let ranks: [String: Range<Int>]
    /// Whether two of the strings are equal.
    private let hasEqualStrings: Bool

    init(_ spelled: some Sequence<String>) {
        var spellings: [String: [String]] = [:]
        for string in spelled where spellings[string]?.contains(where: { Self.isSame($0, string) }) != true {
            spellings[string, default: []].append(string)
        }
        var sorted: [String] = []
        var ranges: [String: Range<Int>] = [:]
        for (string, group) in spellings.sorted(by: { $0.key < $1.key }) {
            ranges[string] = sorted.count..<(sorted.count + group.count)
            sorted += group.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        }
        strings = sorted
        ranks = ranges
        hasEqualStrings = ranges.count < sorted.count
    }

    /// The ranks of the strings equal to `string`, whatever their bytes.
    func ranks(equalTo string: String) -> Range<Int> {
        ranks[string] ?? 0..<0
    }

    /// The rank of the string with the bytes of `string`.
    func rank(of string: String) -> Int? {
        ranks(equalTo: string).first { Self.isSame(strings[$0], string) }
    }

    /// The strings at `ranks`, ascending; of those that are equal, the first.
    func distinct(_ ranks: [Int]) -> [String] {
        guard hasEqualStrings else {
            return ranks.map { strings[$0] }
        }
        var found: [String] = []
        for rank in ranks where found.last != strings[rank] {
            found.append(strings[rank])
        }
        return found
    }

    private static func isSame(_ one: String, _ other: String) -> Bool {
        one.utf8.elementsEqual(other.utf8)
    }
}
