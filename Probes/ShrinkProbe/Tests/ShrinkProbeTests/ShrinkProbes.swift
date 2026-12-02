import PropertyBased
import Testing

// Every property here fails by design, on most runs at the first or one of the first trials, so
// the run measures the shrink loop. Shrinking is on by default with Swift 6.2 and later
// (swift-property-based's default `EnableShrinking` package trait); no test sets `.shrinking`.
// Seeds cannot be set from outside the source (§12.6), so every run draws afresh.

/// A basket line, for the struct-shaped input.
struct Item: Sendable {
    let name: String
    let quantity: Int
    let priceCents: Int

    var value: Int { quantity * priceCents }
}

enum Inputs {
    static let item = zip(Gen.letter.string(of: 1...8), Gen.int(in: 1...20), Gen.int(in: 0...10_000))
        .map { Item(name: $0.0, quantity: $0.1, priceCents: $0.2) }
    static let items = item.array(of: 0...50)
    static let largeItems = item.array(of: 0...200)
    static let intArray = Gen.int(in: 0...1_000).array(of: 0...100)
    static let nested = Gen.int(in: 0...100).array(of: 0...20).array(of: 0...20)
    static let string = Gen.letterOrNumber.string(of: 0...200)
}

/// The per-call cost of the slow variants: an I/O-bound test body.
func slowBody() async {
    try? await Task.sleep(for: .milliseconds(10))
}

// MARK: - Fast bodies

/// The whole Int range; fails for about half the draws and shrinks towards 1,000.
@Test func intWide() async {
    let meter = ShrinkMeter("intWide")
    await propertyCheck(input: Gen.int()) { value in
        #expect(meter.note(value < 1_000))
    }
    meter.report()
}

/// A rare failure: about 1% of draws, so 100 trials find it in about 63% of runs.
@Test func intRare() async {
    let meter = ShrinkMeter("intRare")
    await propertyCheck(input: Gen.int(in: 0...10_000)) { value in
        #expect(meter.note(value < 9_900))
    }
    meter.report()
}

/// A length threshold on a string of up to 200 characters (characters do not shrink; strings
/// shrink by dropping one character at a time).
@Test func stringLength() async {
    let meter = ShrinkMeter("stringLength")
    await propertyCheck(input: Inputs.string) { text in
        #expect(meter.note(text.count < 50))
    }
    meter.report()
}

/// A sum threshold on up to 100 integers in 0...1,000.
@Test func intArraySum() async {
    let meter = ShrinkMeter("intArraySum")
    await propertyCheck(input: Inputs.intArray) { values in
        #expect(meter.note(values.reduce(0, +) < 10_000))
    }
    meter.report()
}

/// A budget on up to 50 three-field structs (zip of a string and two integers).
@Test func structArray() async {
    let meter = ShrinkMeter("structArray")
    await propertyCheck(input: Inputs.items) { items in
        #expect(meter.note(items.reduce(0) { $0 + $1.value } < 1_000_000))
    }
    meter.report()
}

/// The same budget shape with up to 200 structs, to see how the candidate count grows with size.
@Test func structArrayLarge() async {
    let meter = ShrinkMeter("structArrayLarge")
    await propertyCheck(input: Inputs.largeItems) { items in
        #expect(meter.note(items.reduce(0) { $0 + $1.value } < 4_000_000))
    }
    meter.report()
}

/// A sum threshold on up to 20 arrays of up to 20 integers.
@Test func nestedArrays() async {
    let meter = ShrinkMeter("nestedArrays")
    await propertyCheck(input: Inputs.nested) { rows in
        #expect(meter.note(rows.joined().reduce(0, +) < 5_000))
    }
    meter.report()
}

// MARK: - Slow bodies (10 ms per call)

@Test func intWideSlow() async {
    let meter = ShrinkMeter("intWideSlow")
    await propertyCheck(input: Gen.int()) { value in
        await slowBody()
        #expect(meter.note(value < 1_000))
    }
    meter.report()
}

@Test func stringLengthSlow() async {
    let meter = ShrinkMeter("stringLengthSlow")
    await propertyCheck(input: Inputs.string) { text in
        await slowBody()
        #expect(meter.note(text.count < 50))
    }
    meter.report()
}

@Test func intArraySumSlow() async {
    let meter = ShrinkMeter("intArraySumSlow")
    await propertyCheck(input: Inputs.intArray) { values in
        await slowBody()
        #expect(meter.note(values.reduce(0, +) < 10_000))
    }
    meter.report()
}

@Test func structArraySlow() async {
    let meter = ShrinkMeter("structArraySlow")
    await propertyCheck(input: Inputs.items) { items in
        await slowBody()
        #expect(meter.note(items.reduce(0) { $0 + $1.value } < 1_000_000))
    }
    meter.report()
}

@Test func nestedArraysSlow() async {
    let meter = ShrinkMeter("nestedArraysSlow")
    await propertyCheck(input: Inputs.nested) { rows in
        await slowBody()
        #expect(meter.note(rows.joined().reduce(0, +) < 5_000))
    }
    meter.report()
}
