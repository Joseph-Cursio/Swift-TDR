/// One EX-4 repair round in revid's report: the files it excluded and the tests it left out.
struct RevidRepairRound: Decodable, Hashable, Sendable {
    var excluded: [String]
    /// `nil` in a report from before schema 1.11 (E145).
    var leftOut: [RevidLeftOutTest]?

    /// Every file the round changed.
    var files: [String] {
        excluded + (leftOut ?? []).map(\.file)
    }
}
