import Other
import Testing

@Test func standardLabel() throws {
    #expect(Labels.percent(try RateFile.rate("standard")) == "20%")
}

@Test func reducedLabel() throws {
    #expect(Labels.percent(try RateFile.rate("reduced")) == "5%")
}

@Test func zeroLabel() throws {
    #expect(Labels.percent(try RateFile.rate("zero")) == "0%")
}
