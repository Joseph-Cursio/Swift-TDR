import Digits
import Testing

@Test func parsesItsOwnDescription() throws {
    let parsed = try Parser.parse(String(150))
    #expect(parsed == 150)
}
