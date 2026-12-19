import RevidCore

/// The classification of one package between two commits, with what each side's arms need:
/// its inventory and its test sources (paths relative to the package root).
public struct SwiftRevisionAnalysis: Sendable {
    public struct Side: Sendable {
        public var snapshot: InventorySnapshot
        public var sources: [SourceFile]
        /// The side's manifest, layout and paths (SW-8, SW-9).
        public var package: SwiftPackageSide
        /// IN-2: the side's production and test partition hashes, the inputs of its arms' keys.
        public var partitions: PartitionHashes

        public init(
            snapshot: InventorySnapshot,
            sources: [SourceFile],
            package: SwiftPackageSide,
            partitions: PartitionHashes = PartitionHashes(blobs: [:]) { _ in .other }
        ) {
            self.snapshot = snapshot
            self.sources = sources
            self.package = package
            self.partitions = partitions
        }

        /// E119: this side's test targets by the module names its runners use.
        public var moduleNames: TestModuleNames {
            TestModuleNames(targets: snapshot.entries.map(\.key.module))
        }

        /// NO-3: failure sites for this side's runs; a `#fileID`-spelled issue path names a test
        /// file through the side's own layout and paths (NO-2, E90).
        public var locator: FailureSiteLocator {
            FailureSiteLocator(
                entries: snapshot.entries, sources: sources,
                fileIDs: FileIDIndex(paths: package.paths, layout: package.layout)
            )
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
