import Foundation

/// The code host the frame and pull-request lists are read from. ``GitHubCLIHost`` is GitHub
/// through `gh api`; tests answer with canned JSON.
public protocol CorpusHost {
    /// The response body of a GraphQL query. A body with `data` is returned even when it also
    /// carries `errors` (a not-found alias); the caller reads both.
    func graphQL(query: String) throws -> Data

    /// The body of a REST `GET` of `path` (with its query string) under media type `accept`.
    func raw(path: String, accept: String) throws -> Data
}
