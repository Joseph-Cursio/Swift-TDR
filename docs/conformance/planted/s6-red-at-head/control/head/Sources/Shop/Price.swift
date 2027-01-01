/// A price in a shop.
public struct Price {
    public let amount: Int
    public let currency: String

    public init(amount: Int, currency: String) {
        self.amount = amount
        self.currency = currency
    }

    public var doubled: Int { amount * 2 }
}
