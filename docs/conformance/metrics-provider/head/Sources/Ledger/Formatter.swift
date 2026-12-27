struct Formatter {
    var symbol = "$"

    /// Cyclomatic 4 and cognitive 3 at base; 11 and 14 here (Appendix A.1's figures).
    func formatAmount(_ cents: Int) -> String {
        guard cents != 0 else {
            return symbol + "0"
        }
        var digits = String(abs(cents))
        if cents < 0 {
            if digits.count > 2 || symbol.isEmpty {
                digits = "-" + digits
            } else {
                digits = "(" + digits + ")"
            }
        }
        for character in symbol where character == "$" {
            if digits.isEmpty && symbol.count > 1 {
                digits.append(character)
            } else {
                digits = symbol + digits
            }
        }
        return digits.count > 9 ? String(digits.prefix(9)) : digits.isEmpty ? symbol : digits
    }

    /// `pad(_:)` renamed, with the same body.
    func padded(_ text: String) -> String {
        text.isEmpty ? " " : text
    }

    /// An overload pair: the same symbol, told apart by their keys.
    func render(_ value: Int) -> String {
        String(value)
    }

    func render(_ value: Double) -> String {
        if value.isNaN {
            return "?"
        }
        return value.isInfinite ? "∞" : String(value)
    }
}
