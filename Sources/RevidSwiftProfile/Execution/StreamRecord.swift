/// One JSON line of the Swift Testing event stream (§12.1).
struct StreamRecord: Decodable, Hashable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case kind, version, payload
    }

    /// `test` or `event`.
    var kind: String
    /// The stream version that wrote the record: `6.4.0` at the stable versions, the number
    /// `0` or `1` at the unstable ones (kept as text so the version check can name it, SW-2).
    var version: String?
    var payload: StreamPayload

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(String.self, forKey: .kind)
        payload = try container.decode(StreamPayload.self, forKey: .payload)
        if let text = try? container.decodeIfPresent(String.self, forKey: .version) {
            version = text
        } else if let number = try? container.decodeIfPresent(Int.self, forKey: .version) {
            version = String(number)
        } else {
            version = nil
        }
    }
}
