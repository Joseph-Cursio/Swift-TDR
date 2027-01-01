import TDReviewCore

/// E145: a test that repair may leave out of its file: its declaration's lines, attributes included.
struct RepairTest: Hashable, Sendable {
    var name: String
    var span: LineSpan

    /// The function's name alone: `total` for `ShopTests.PriceTests/total(of:)`.
    var functionName: String {
        let function = name.split(separator: "/", maxSplits: 1).last.map(String.init) ?? name
        return String(function.prefix { $0 != "(" }).replacing("`", with: "")
    }

    init(name: String, span: LineSpan) {
        self.name = name
        self.span = span
    }

    init(_ entry: InventoryEntry) {
        self.init(name: entry.key.description, span: entry.span)
    }
}
