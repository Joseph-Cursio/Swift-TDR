struct Money {
    var cents: Int

    /// Cyclomatic 6 here, 4 at head (Appendix A.1's figures).
    func formatted(locale: String?) -> String {
        guard let locale, !locale.isEmpty else {
            return "\(cents)"
        }
        switch locale {
        case "de": return "\(cents) €"
        case "en": return cents < 0 ? "-$\(-cents)" : "$\(cents)"
        default: return "\(cents)"
        }
    }

    /// Its parameter's type changes at head, so its key does; its symbol stays.
    func scaled(by factor: Int) -> Money {
        Money(cents: cents * factor)
    }

    private func isZero() -> Bool {
        cents == 0
    }
}
