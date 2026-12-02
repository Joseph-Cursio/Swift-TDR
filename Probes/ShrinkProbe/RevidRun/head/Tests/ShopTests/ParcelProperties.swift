import PropertyBased
import Shop
import Testing

// The shapes of the ShrinkProbe tests structArraySlow and nestedArraysSlow, against Basket.parcels:
// each body waits 10 ms, as an I/O-bound test would.

let itemGen = zip(Gen.letter.string(of: 1...8), Gen.int(in: 1...20), Gen.int(in: 0...10_000))
    .map { Item(name: $0.0, quantity: $0.1, priceCents: $0.2) }

@Test func parcelsOfItemsFitTheLimit() async {
    await propertyCheck(input: itemGen.array(of: 0...50)) { items in
        try? await Task.sleep(for: .milliseconds(10))
        let parcels = Basket.parcels(items, limit: 1_000_000, value: \.value)
        #expect(parcels.allSatisfy { Basket.total($0) < 1_000_000 })
    }
}

@Test func parcelsOfCartsFitTheLimit() async {
    await propertyCheck(input: Gen.int(in: 0...100).array(of: 0...20).array(of: 0...20)) { carts in
        try? await Task.sleep(for: .milliseconds(10))
        let parcels = Basket.parcels(Array(carts.joined()), limit: 5_000) { $0 }
        #expect(parcels.allSatisfy { $0.reduce(0, +) < 5_000 })
    }
}
