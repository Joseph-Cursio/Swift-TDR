struct Money {
    var cents: Int

    /// Cyclomatic 6 at base, 4 here (Appendix A.1's figures).
    func formatted(locale: String?) -> String {
        switch locale {
        case "de": return "\(cents) €"
        case "en": return cents < 0 ? "-$\(-cents)" : "$\(cents)"
        default: return "\(cents)"
        }
    }

    /// Its parameter's type was `Int` at base, so its key changes; its symbol stays.
    func scaled(by factor: Double) -> Money {
        Money(cents: Int(Double(cents) * factor))
    }

    private func isZero() -> Bool {
        cents == 0
    }

    static func zero() -> Money {
        Money(cents: 0)
    }
}
