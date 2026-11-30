/// Turns a profile's raw inventory into one with unique keys (ID-3, SW-5a).
///
/// Keys exclude source location, so two tests can share one: a `private`
/// `@Test` with the same name in two files of a module, or parameterised tests
/// overloaded on argument type. A collision is never merged silently. Every
/// entry in a colliding group gets its file path as a tie-breaker and the
/// `location-dependent` flag.
public enum IdentityResolver {
    /// Adds a tie-breaker and the `location-dependent` flag to every entry whose
    /// key is shared, then sorts by key so output order is stable (NFR-1).
    public static func resolveCollisions(_ entries: [InventoryEntry]) -> [InventoryEntry] {
        let counts = Dictionary(grouping: entries.indices) { entries[$0].key }
        var resolved = entries
        for indices in counts.values where indices.count > 1 {
            for index in indices {
                resolved[index].key.tieBreakerFile = resolved[index].file
                resolved[index].flags.insert(.locationDependent)
            }
        }
        return resolved.sorted { lhs, rhs in
            lhs.key == rhs.key ? lhs.span.start < rhs.span.start : lhs.key < rhs.key
        }
    }

    /// Keys still duplicated after tie-breaking, e.g. two overloads in one file.
    /// The caller must report these; they are not resolved by file path alone.
    public static func unresolvedCollisions(in entries: [InventoryEntry]) -> [TestKey] {
        Dictionary(grouping: entries, by: \.key)
            .filter { $0.value.count > 1 }
            .keys
            .sorted()
    }
}
