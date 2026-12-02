/// Why a text is not a number this parser accepts.
public enum ParseError: Error {
    case outOfRange
}

public enum Parser {
    /// The integer `text` spells, `nil` when it spells none.
    public static func parse(_ text: String) throws -> Int? {
        guard let value = Int(text) else { return nil }
        guard value >= 0, value < 100 else { throw ParseError.outOfRange }
        return value
    }
}
