/// The stream version that wrote a record: `6.4.0` at the stable versions, the number `0` or `1` at the unstable ones,
/// kept as text so the version check can name it (SW-2). Decodable by itself, since the rest of a record of another
/// version may have another shape (E124).
struct StreamRecordVersion: Decodable, Hashable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case version
    }

    /// `nil` for a record without a version.
    var text: String?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let version = try? container.decodeIfPresent(String.self, forKey: .version) {
            text = version
        } else if let number = try? container.decodeIfPresent(Int.self, forKey: .version) {
            text = String(number)
        }
    }
}
