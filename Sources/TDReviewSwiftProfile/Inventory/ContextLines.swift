import TDReviewCore

/// SW-14: the `member<TAB>text` lines a target's declarations contribute to its tests' contexts, each spelled once and
/// ranked (``RankedSpellings``), since a test reaches much of a large target.
struct ContextLines {
    private let lines: RankedSpellings
    private let members: RankedSpellings
    /// Rank of a line → rank of its member.
    private let memberRanks: [Int]

    var count: Int { lines.strings.count }

    init(_ spelled: some Sequence<String>) {
        let ranked = RankedSpellings(spelled)
        let spelledMembers = ranked.strings.map(Self.member)
        let rankedMembers = RankedSpellings(spelledMembers)
        lines = ranked
        members = rankedMembers
        memberRanks = spelledMembers.compactMap(rankedMembers.rank)
    }

    /// The rank of `line`; `nil` when no declaration contributes it.
    func rank(of line: String) -> Int? {
        lines.rank(of: line)
    }

    /// Adds a test's own `line` to what it reached, unless that has an equal one: marks its rank, or returns it when it
    /// has none.
    func adding(_ line: String, to isReached: inout [Bool]) -> String? {
        guard !lines.ranks(equalTo: line).contains(where: { isReached[$0] }) else { return nil }
        guard let rank = lines.rank(of: line) else { return line }
        isReached[rank] = true
        return nil
    }

    /// The members and the hash of a test whose context is the lines at `reached`, ascending, and its `own` lines,
    /// which have no rank.
    func context(reached: [Int], own: [String]) -> (members: [String], hash: String) {
        var isMember = [Bool](repeating: false, count: members.strings.count)
        for rank in reached {
            isMember[memberRanks[rank]] = true
        }
        var testMembers = members.distinct(isMember.indices.filter { isMember[$0] })
        var testLines = lines.distinct(reached)
        if !own.isEmpty {
            testMembers = Set(testMembers + own.map(Self.member)).sorted()
            testLines = (testLines + own).sorted()
        }
        return (testMembers, ContentHash.sha256(testLines.joined(separator: "\n")))
    }

    private static func member(of line: String) -> String {
        String(line.prefix { $0 != "\t" })
    }
}
