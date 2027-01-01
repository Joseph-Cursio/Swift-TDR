/// Why a failed `gh api` call is tried again, which decides how long ``GitHubCLIHost`` waits first.
enum RetryClass: Hashable, Sendable {
    /// A transient server or network failure (HTTP 502, 503 or 504, a reset connection, a timeout,
    /// GraphQL's "something went wrong" timeout): 2, 4, 8, 16 s.
    case transient
    /// A secondary rate limit: GitHub asks for at least a minute, so 60, 120, 240, 480 s.
    case rateLimit
}
