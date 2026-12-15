/// What a failed git command that talks to a remote says about the remote, read from its standard error
/// (git runs with `LC_ALL=C`). Only ``objectAbsent`` and ``repositoryAbsent`` are facts about what the
/// remote has; everything else is about this run, so an unknown message never reads as an object that is
/// gone.
enum RemoteFailure: Hashable, Sendable {
    /// The remote answered that it has no such commit or ref.
    case objectAbsent
    /// The remote serves no such repository to an anonymous client (GitHub asks for a user name when a
    /// repository is gone or private), or the transport policy refuses its URL.
    case repositoryAbsent
    /// The remote does not serve a commit by name; it may still be on a branch there, so this says nothing
    /// about whether the remote has it.
    case refusedByName
    /// git found nothing to ask a remote for: the checkout does not record the submodule or its URL.
    case notRecorded
    /// The network or the server failed; the same command may succeed on another try.
    case transient
    /// Anything else.
    case other

    /// git's and upload-pack's answers that a commit or ref does not exist or is not served.
    static let objectMarkers = ["not our ref", "couldn't find remote ref"]
    /// git's messages for a repository that is gone, private or refused.
    static let repositoryMarkers = [
        "could not read username", "repository not found", "' not found", "does not exist",
        "does not appear to be a git repository", "' not allowed",
    ]
    /// git's message for a server that serves only the tips it advertises.
    static let refusalMarkers = ["unadvertised object"]
    /// `git submodule`'s messages for a path the checkout, or its `.gitmodules`, does not have.
    static let recordMarkers = ["did not match any file", "no url found for submodule path"]
    /// git's and curl's messages for a failed connection, a broken transfer, HTTP 429 and HTTP 5xx.
    static let transientMarkers = [
        "rpc failed", "early eof", "hung up unexpectedly", "unexpected disconnect", "connection reset",
        "connection refused", "recv failure", "send failure", "broken pipe", "could not resolve host",
        "could not resolve proxy", "failed to connect", "could not connect", "couldn't connect",
        "network is unreachable", "timed out", "timeout", "ssl_connect", "ssl_error", "ssl connect error",
        "gnutls_handshake", "empty reply from server", "transfer closed", "http/2 stream", "http2 framing",
        "returned error: 429", "returned error: 5",
    ]

    /// The failure `stderr` describes; an answer about the object or repository comes before a broken
    /// connection, which git often reports after it.
    init(stderr: String) {
        let text = stderr.lowercased()
        if Self.objectMarkers.contains(where: text.contains) {
            self = .objectAbsent
        } else if Self.repositoryMarkers.contains(where: text.contains) {
            self = .repositoryAbsent
        } else if Self.refusalMarkers.contains(where: text.contains) {
            self = .refusedByName
        } else if Self.recordMarkers.contains(where: text.contains) {
            self = .notRecorded
        } else if Self.transientMarkers.contains(where: text.contains) {
            self = .transient
        } else {
            self = .other
        }
    }
}
