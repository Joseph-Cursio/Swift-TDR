/// Whether `total` is a plausible total for `prices`.
func plausibleTotal(_ total: Int, for prices: [Int]) -> Bool {
    total >= prices.reduce(0, +)
}
