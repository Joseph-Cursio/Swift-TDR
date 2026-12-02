import Digits
import PropertyBased
import Testing

@Test func parsesItsOwnDescription() async {
    await propertyCheck(input: Gen.int(in: 0...999)) { number throws in
        #expect(try Parser.parse(String(number)) == number)
    }
}
