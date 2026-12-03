/// One EX-4 repair round in revid's report: the files it excluded.
struct RevidRepairRound: Decodable, Hashable, Sendable {
    var excluded: [String]
}
