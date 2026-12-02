import Testing

@Test func firstVisit() async throws {
    Visits.enter()
    try await Task.sleep(for: .milliseconds(500))
    #expect(Visits.current >= 1)
}

@Test func secondVisit() async throws {
    Visits.enter()
    try await Task.sleep(for: .milliseconds(500))
    #expect(Visits.current >= 1)
}
