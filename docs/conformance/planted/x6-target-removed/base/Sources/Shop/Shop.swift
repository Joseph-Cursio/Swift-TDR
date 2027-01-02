/// The sum of the prices.
public func total(_ prices: [Int]) -> Int {
    prices.reduce(0, +)
}

/// What is left of the stock after a sale.
public func remaining(_ stock: Int, selling count: Int) -> Int {
    max(0, stock - count)
}
