import RevidCore

/// The classification of one package between two commits, with what each side's arms need:
/// its inventory and its test sources (paths relative to the package root).
public struct SwiftRevisionAnalysis: Sendable {
    public struct Side: Sendable {
        public var snapshot: InventorySnapshot
        public var sources: [SourceFile]

        public init(snapshot: InventorySnapshot, sources: [SourceFile]) {
            self.snapshot = snapshot
            self.sources = sources
        }

        /// NO-3: failure sites for this side's runs.
        public var locator: FailureSiteLocator {
            FailureSiteLocator(entries: snapshot.entries, sources: sources)
        }
    }

    public var result: ClassificationResult
    public var base: Side
    public var head: Side

    public init(result: ClassificationResult, base: Side, head: Side) {
        self.result = result
        self.base = base
        self.head = head
    }

    /// The side a revision names.
    public func side(_ revision: Revision) -> Side {
        revision == .base ? base : head
    }
}
