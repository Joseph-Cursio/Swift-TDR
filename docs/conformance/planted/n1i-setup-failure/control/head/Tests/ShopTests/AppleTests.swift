import Shop
import Testing

struct AppleTests {
    let pear: Int

    init() throws {
        pear = try #require(Catalogue.price(of: "pear"))
    }

    @Test func applePrice() {
        #expect(Catalogue.price(of: "apple") == pear + 20)
    }
}
