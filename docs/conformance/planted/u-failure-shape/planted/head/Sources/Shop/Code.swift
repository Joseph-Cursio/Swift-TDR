public enum Code {
    /// The error `parse(_:)` throws for a code it cannot read.
    public struct Unreadable: Error {
        public let text: String
    }

    /// The shelf number of a code such as "A1": the letter's position times six plus the digit.
    public static func parse(_ text: String) throws -> Int {
        guard text.count > 2, let letter = text.first, let digit = text.last?.wholeNumberValue else {
            throw Unreadable(text: text)
        }
        let row = Int(letter.asciiValue ?? 65) - 65
        return row * 6 + digit + 5
    }
}
