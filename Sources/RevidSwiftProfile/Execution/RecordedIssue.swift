/// An issue as the stream recorded it, with its messages (SW-1).
struct RecordedIssue: Sendable {
    var issue: StreamIssue
    var messages: [StreamMessage]
}
