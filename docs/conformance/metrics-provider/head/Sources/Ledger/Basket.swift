struct Basket {
    var prices: [Int]

    init(prices: [Int]) {
        self.prices = prices
    }

    /// The range of a computed property is its braces only.
    @available(*, deprecated)
    var total: Int {
        prices.isEmpty ? 0 : prices.reduce(0, +)
    }

    var first: Int {
        get {
            prices.first ?? 0
        }
        set {
            prices.insert(newValue, at: 0)
        }
    }

    /// `label(_:)` renamed, with the same body.
    func labelled(_ price: Int) -> String {
        if price < 0 {
            return "refund"
        }
        return price > 99 ? "large" : "small"
    }

    /// New, under the renamed function's old name.
    func label(_ text: String) -> String {
        text
    }

    /// Two local functions of one signature: their keys are told apart by position only.
    func steps(_ up: Bool) -> Int {
        if up {
            func step(_ value: Int) -> Int {
                value + 1
            }
            return step(prices.count)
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

    /// Both overloads change their parameter's type here and nothing else: their bodies tell them apart.
    func adds(_ price: Int8) -> Bool {
        prices.isEmpty
    }

    func adds(_ price: Float) -> Bool {
        prices.count == 1
    }
}
