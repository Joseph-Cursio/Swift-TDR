/// An `issueRecorded` event's `issue` (SW-1). `isFailure` and `severity` are stable from
/// version 6.3; `_backtrace`, `_expression` and `_error` exist only at version 0 and are not
/// decoded (SW-2, E4).
struct StreamIssue: Decodable, Hashable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case isFailure, isKnown, severity, sourceLocation
    }

    var isFailure: Bool
    var isKnown: Bool
    /// Both `isFailure` and `isKnown` were present: without them the issue cannot be read (NO-1).
    var isReadable: Bool
    var severity: String?
    var sourceLocation: StreamSourceLocation?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let failure = try container.decodeIfPresent(Bool.self, forKey: .isFailure)
        let known = try container.decodeIfPresent(Bool.self, forKey: .isKnown)
        isFailure = failure == true
        isKnown = known == true
        isReadable = failure != nil && known != nil
        severity = try container.decodeIfPresent(String.self, forKey: .severity)
        sourceLocation = try container.decodeIfPresent(StreamSourceLocation.self, forKey: .sourceLocation)
    }
}
