import Testing

@Test func firstVisit() async throws {
    Visits.enter()
    try await Task.sleep(for: .milliseconds(500))
    if Visits.current > 1 {
        fatalError("another test ran in this process")
    }
}

@Test func secondVisit() async throws {
    Visits.enter()
    try await Task.sleep(for: .milliseconds(500))
    if Visits.current > 1 {
        fatalError("another test ran in this process")
    }
}
