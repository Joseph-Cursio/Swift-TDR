/// A price in a shop.
public struct Price {
    public let amount: Int

    public init(amount: Int) {
        self.amount = amount
    }

    public var doubled: Int { amount * 2 }
}
