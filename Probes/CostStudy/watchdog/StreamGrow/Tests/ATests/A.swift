import Testing
@Suite(.serialized) struct A {
    @Test func a1() { #expect(true) }
    @Test func a2() async throws { try await Task.sleep(for: .seconds(8)); #expect(true) }
    @Test func a3() async throws { try await Task.sleep(for: .seconds(8)); #expect(true) }
}
