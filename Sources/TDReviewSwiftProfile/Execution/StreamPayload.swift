/// The payload of a stream record: a `test` record (a suite or function the run will
/// report on) or an `event`.
struct StreamPayload: Decodable, Hashable, Sendable {
    /// `suite` / `function` for test records; the event kind for events.
    var kind: String
    /// A test record's runner ID.
    var id: String?
    /// The test an event is about.
    var testID: String?
    var displayName: String?
    var sourceLocation: StreamSourceLocation?
    var issue: StreamIssue?
    var messages: [StreamMessage]?
    /// An event's time; only its wall-clock part is read (E111).
    var instant: StreamInstant?
}
