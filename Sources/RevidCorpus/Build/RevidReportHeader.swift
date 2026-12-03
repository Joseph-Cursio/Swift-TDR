/// revid's report header (RP-1), read for its arms and disclosure lines.
struct RevidReportHeader: Decodable, Hashable, Sendable {
    var arms: [RevidArmEntry]
    var disclosures: [String]?
}
