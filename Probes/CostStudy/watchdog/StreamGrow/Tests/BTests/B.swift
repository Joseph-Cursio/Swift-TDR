import Testing
@Test func b1() async throws { try await Task.sleep(for: .seconds(8)); #expect(true) }
