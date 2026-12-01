/// IN-2: one revision's two synthetic tree hashes, each a ``ContentHash`` over the sorted
/// `(path, blob SHA)` pairs of one ``TreePartition``. SHAs are inputs, not identities: two
/// commits with the same files in a partition (a reword, a reorder reaching the same tree) hash
/// alike.
public struct PartitionHashes: Hashable, Sendable, Codable {
    public var production: String
    public var test: String

    public init(production: String, test: String) {
        self.production = production
        self.test = test
    }

    /// The hashes of `blobs` (`[path: blob SHA]`, paths relative to the package root), each path
    /// placed by `classify`'s IN-6 class.
    public init(blobs: [String: String], classify: (String) -> PathClass) {
        var partitions: [TreePartition: [String: String]] = [:]
        for (path, sha) in blobs {
            partitions[TreePartition(classify(path)), default: [:]][path] = sha
        }
        self.init(production: Self.hash(partitions[.production] ?? [:]), test: Self.hash(partitions[.test] ?? [:]))
    }

    /// The hash of one revision's partition.
    public func hash(of partition: TreePartition) -> String {
        partition == .production ? production : test
    }

    /// IN-2: SHA-256 over `path NUL sha LF` lines in byte order of the path (git's order), so the
    /// hash never depends on dictionary order (NFR-1).
    public static func hash(_ blobs: [String: String]) -> String {
        let paths = blobs.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        let lines = paths.map { "\($0)\u{0}\(blobs[$0] ?? "")\n" }
        return ContentHash.sha256(lines.joined())
    }
}
