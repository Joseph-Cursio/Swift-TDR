/// E7: an enclosing suite's skip, which its tests that never started inherit.
struct SuiteSkip: Sendable {
    var messages: [StreamMessage]
    var location: StreamSourceLocation?
}
