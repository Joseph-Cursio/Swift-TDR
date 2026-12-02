public enum Reading {
    /// Degrees Celsius for a temperature in degrees Fahrenheit.
    public static func celsius(fromFahrenheit fahrenheit: Double) -> Double {
        (fahrenheit - 32) * 5 / 9
    }

    /// Degrees Fahrenheit for a temperature in degrees Celsius.
    public static func fahrenheit(fromCelsius celsius: Double) -> Double {
        celsius * 9 / 5 + 32
    }

    /// The unit labels in display order.
    public static var units: [String] {
        #if GAUGE_METRIC_FIRST
        ["°C", "°F"]
        #else
        ["°F", "°C"]
        #endif
    }
}
