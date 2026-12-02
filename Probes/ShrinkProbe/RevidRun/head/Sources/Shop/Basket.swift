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

    /// Splits `elements` into parcels whose values each stay under `limit`: a new parcel starts
    /// whenever the next element would reach it.
    public static func parcels<Element>(_ elements: [Element], limit: Int, value: (Element) -> Int) -> [[Element]] {
        var result: [[Element]] = []
        var current: [Element] = []
        var sum = 0
        for element in elements {
            if !current.isEmpty, sum + value(element) >= limit {
                result.append(current)
                current = []
                sum = 0
            }
            current.append(element)
            sum += value(element)
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }
}
