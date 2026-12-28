/// One JSON line of the Swift Testing event stream (§12.1).
struct StreamRecord: Decodable, Hashable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case kind, payload
    }

    /// `test` or `event`.
    var kind: String
    var version: StreamRecordVersion
    var payload: StreamPayload

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try StreamRecordVersion(from: decoder)
        kind = try container.decode(String.self, forKey: .kind)
        payload = try container.decode(StreamPayload.self, forKey: .payload)
    }
}
