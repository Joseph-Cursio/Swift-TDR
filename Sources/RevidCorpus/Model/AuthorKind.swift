/// Who opened a pull request, as far as the ordinary-PR rule needs to know. Logins are not stored.
public enum AuthorKind: String, Codable, CaseIterable, Hashable, Sendable {
    /// A user account.
    case user
    /// A bot: GitHub's `Bot` type, or a login ending `[bot]`.
    case bot
    /// A deleted account (GitHub returns no author).
    case ghost
}
