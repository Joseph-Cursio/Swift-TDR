import Foundation

/// A replayed draw: whether recomputing it offline gave the committed `draw.json` bytes from the frame
/// its ledger entry recorded.
public struct DrawReplay: Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// Whether the frame matches the ledger entry's and the recomputed bytes equal the committed ones.
    public var matches: Bool
    /// Whether the current frame's digest is the one the ledger entry recorded.
    public var frameMatches: Bool
    /// The recomputed `draw.json` (the committed bytes when it could not be recomputed).
    public var recomputed: Data
    /// Why the draw could not be recomputed under a changed frame (nil: it was recomputed).
    public var recomputeError: String?

    /// A replay of the given values.
    public init(
        name: String, matches: Bool, recomputed: Data, frameMatches: Bool = true, recomputeError: String? = nil
    ) {
        self.name = name
        self.matches = matches
        self.frameMatches = frameMatches
        self.recomputed = recomputed
        self.recomputeError = recomputeError
    }
}
