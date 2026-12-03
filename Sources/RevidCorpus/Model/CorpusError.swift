/// Why a corpus step stopped. Every case is a usage, input or refusal error (exit 2), or a host
/// failure; a replay mismatch is an outcome, not an error.
public enum CorpusError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The step refuses to run in this state.
    case refusal(String)
    /// An input file or argument is missing.
    case missingInput(String)
    /// An input file or argument does not read.
    case invalidInput(String)
    /// The host (`gh`) failed.
    case host(String)

    /// The message, prefixed by its kind.
    public var description: String {
        switch self {
        case .refusal(let message): "refused: \(message)"
        case .missingInput(let message): "missing input: \(message)"
        case .invalidInput(let message): "invalid input: \(message)"
        case .host(let message): "host error: \(message)"
        }
    }
}
