import Lib
import Testing

@Test func passes() { #expect(alpha() == 1) }

@Suite struct Own {
    @Test func fails() { #expect(alpha() == 2) }
}
