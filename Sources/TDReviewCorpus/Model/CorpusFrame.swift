import Foundation
import TDReviewCore

/// A frame: `frame.json`'s header and `frame-repos.jsonl`'s lines, sorted by URL.
public struct CorpusFrame: Hashable, Sendable {
    /// The header.
    public var header: FrameHeader
    /// One entry per package-list URL, sorted by URL.
    public var repos: [FrameRepo]

    /// A frame of `header` and `repos`.
    public init(header: FrameHeader, repos: [FrameRepo]) {
        self.header = header
        self.repos = repos
    }

    /// The frame's digest: SHA-256 of the canonical re-encoding of the decoded frame, the bytes
    /// ``CorpusStore/writeFrame(_:)`` writes for it (`frame.json`, then `frame-repos.jsonl` sorted by
    /// URL). A frame whose content changed after a draw reads differently from the one every ledger entry
    /// recorded; reformatting, unknown keys or reordered lines do not, since the draw reads only the
    /// decoded content.
    public func digest() throws -> String {
        var bytes = try CorpusCoding.json(header)
        bytes.append(try CorpusCoding.jsonLines(repos.sorted { $0.url < $1.url }))
        return ContentHash.sha256(bytes)
    }
}
