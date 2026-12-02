import Shop
import Testing

@Test func parsesCode() throws {
    let shelf = try Code.parse("A1")
    #expect(shelf == 1)
}
