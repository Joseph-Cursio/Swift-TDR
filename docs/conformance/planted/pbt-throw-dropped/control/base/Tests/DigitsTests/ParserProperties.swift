import Digits
import PropertyBased
import Testing

@Test func parsesItsOwnDescription() async {
    await propertyCheck(input: Gen.int(in: 0...999)) { number in
        let parsed = try #require(try? Parser.parse(String(number)))
        #expect(parsed == number)
    }
}
