import Shop
import Testing

struct AppleTests {
    let price: Int

    init() throws {
        price = try #require(Catalogue.price(of: "apple"))
    }

    @Test func applePrice() {
        #expect(price == 120)
    }
}
