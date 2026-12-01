/// A decision record and the letter its decisions carry (`D` or `E`).
public struct DecisionRecord: Sendable {
    /// The record's text.
    public let source: SourceText
    /// `D` for classification decisions, `E` for execution decisions.
    public let letter: Character

    /// Creates a decision record.
    public init(source: SourceText, letter: Character) {
        self.source = source
        self.letter = letter
    }
}
