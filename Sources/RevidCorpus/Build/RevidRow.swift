/// One row of revid's report, read for its cells keyed by arm.
struct RevidRow: Decodable, Hashable, Sendable {
    var cells: [String: RevidCell]
}
