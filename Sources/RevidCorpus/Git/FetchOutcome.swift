/// Whether the clone has an object after `corpus fetch` asked for it.
enum FetchOutcome: Hashable, Sendable {
    /// The clone has it.
    case present
    /// The remote answered that it does not have it.
    case absent
    /// No answer: the fetch failed for another reason, with git's message.
    case unreached(String)
}
