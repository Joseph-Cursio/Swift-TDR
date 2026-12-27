struct Basket {
    var prices: [Int]

    init(prices: [Int]) {
        self.prices = prices
    }

    /// The range of a computed property is its braces only.
    @available(*, deprecated)
    var total: Int {
        prices.reduce(0, +)
    }

    var first: Int {
        get {
            prices.first ?? 0
        }
        set {
            prices.insert(newValue, at: 0)
        }
    }

    /// Renamed `labelled(_:)` at head, where a new overload takes its old name.
    func label(_ price: Int) -> String {
        if price < 0 {
            return "refund"
        }
        return price > 99 ? "large" : "small"
    }

    /// Two local functions of one signature at head: their keys are told apart by position only.
    func steps(_ up: Bool) -> Int {
        if up {
            return prices.count
        } else {
            func step(_ value: Int) -> Int {
                if value > 9 {
                    return value - 1
                }
                return value > 0 ? value : 0
            }
            return step(prices.count)
        }
    }

    /// Both overloads change their parameter's type at head and nothing else: their bodies tell them apart.
    func adds(_ price: Int) -> Bool {
        prices.isEmpty
    }

    func adds(_ price: Double) -> Bool {
        prices.count == 1
    }
}
