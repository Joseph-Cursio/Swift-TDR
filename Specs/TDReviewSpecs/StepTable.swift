import Gherkin

/// A step's table read by its header, whose columns a feature may leave out but not invent.
struct StepTable<Column: RawRepresentable & CaseIterable> where Column.RawValue == String {
    let header: [String]
    let columns: [Column]
    let rows: [[String]]

    /// Reads `table`. A column no case names fails, and so does one named twice, or a first column
    /// other than `first`, which says what each row is about.
    init(_ table: DataTable, first: Column) throws {
        header = table.header ?? []
        rows = Array(table.rows.dropFirst())
        let known = Column.allCases.map(\.rawValue).joined(separator: ", ")
        columns = try header.map { name in
            guard let column = Column(rawValue: name) else {
                throw StepFailure("The table has a column \"\(name)\". Its columns can be \(known).")
            }
            return column
        }
        try expect(Set(header).count == header.count, "The table names a column twice.")
        try expect(header.first == first.rawValue, "The table's first column is \"\(first.rawValue)\".")
        try expect(header.count > 1, "The table has only the column \"\(first.rawValue)\", so it says nothing.")
    }

    /// Fails unless the table's rows are `items`, one row each, in order, with each column read by `value`.
    func check<Item>(_ items: [Item], what: String, value: (Column, Item) -> String) throws {
        let actual = items.map { item in columns.map { value($0, item) } }
        try expectEqual(rows: actual, rows, what: what, header: header)
    }
}
