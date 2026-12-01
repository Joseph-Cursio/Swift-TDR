/// One human-readable message of a stream record: a symbol (`fail`, `details`, …) and text.
struct StreamMessage: Decodable, Hashable, Sendable {
    var symbol: String?
    var text: String
}
