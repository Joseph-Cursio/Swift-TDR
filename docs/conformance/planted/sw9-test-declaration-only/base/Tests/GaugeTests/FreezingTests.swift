import Gauge
import Testing

@Test func freezingPoint() {
    #if LENIENT
    #expect(Reading.celsius(fromFahrenheit: 32) < 1)
    #else
    #expect(Reading.celsius(fromFahrenheit: 32) == 0)
    #endif
}
