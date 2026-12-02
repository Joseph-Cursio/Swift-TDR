import Shop
import Testing

@Test func totalRoundsDown() {
    #expect(Price.total([101, 50]) == 150)
}

@Test func totalRoundsUp() {
    #expect(Price.total([103, 50]) == 155)
}
