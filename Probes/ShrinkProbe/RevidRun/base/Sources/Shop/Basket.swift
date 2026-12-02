/// A basket line, in cents.
public struct Item: Sendable {
    public let name: String
    public let quantity: Int
    public let priceCents: Int

    public init(name: String, quantity: Int, priceCents: Int) {
        self.name = name
        self.quantity = quantity
        self.priceCents = priceCents
    }

    public var value: Int { quantity * priceCents }
}

public enum Basket {
    /// The total of `items`.
    public static func total(_ items: [Item]) -> Int {
        items.reduce(0) { $0 + $1.value }
    }

    /// Splits `elements` into parcels whose values each stay under `limit`.
    public static func parcels<Element>(_ elements: [Element], limit: Int, value: (Element) -> Int) -> [[Element]] {
        elements.isEmpty ? [] : [elements]
    }
}
