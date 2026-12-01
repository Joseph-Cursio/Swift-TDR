import Foundation
import RevidCore

/// A tier whose hybrid arms are not built yet (EX-1).
public struct UnsupportedTierError: Error, Equatable, LocalizedError {
    public var tier: Tier

    public init(tier: Tier) {
        self.tier = tier
    }

    public var errorDescription: String? {
        "tier \(tier.rawValue) needs the hybrid arms R01 / R10, which are not built yet; pass --tier 0"
    }
}
