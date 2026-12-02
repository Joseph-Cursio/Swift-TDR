public enum Price {
    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        var sum = 0
        for index in 1..<items.count {
            sum += items[index]
        }
        return sum
    }
}
