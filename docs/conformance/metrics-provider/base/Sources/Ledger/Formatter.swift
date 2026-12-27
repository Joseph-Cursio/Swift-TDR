struct Formatter {
    var symbol = "$"

    /// Cyclomatic 4 and cognitive 3 here; 11 and 14 at head (Appendix A.1's figures).
    func formatAmount(_ cents: Int) -> String {
        if cents == 0 {
            return symbol + "0"
        }
        if cents < 0 {
            return "-" + symbol + String(-cents)
        }
        return cents > 99 ? symbol + String(cents / 100) : String(cents)
    }

    /// Renamed at head with the same body.
    func pad(_ text: String) -> String {
        text.isEmpty ? " " : text
    }

    /// An overload pair: the same symbol, told apart by their keys.
    func render(_ value: Int) -> String {
        String(value)
    }

    func render(_ value: Double) -> String {
        value.isNaN ? "?" : String(value)
    }
}
