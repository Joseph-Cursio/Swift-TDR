import Foundation

/// `td-review inventory --format json` (ID-1): the entries as pretty-printed JSON with sorted keys,
/// so the output is byte-identical across runs (NFR-1) and comparable with the frozen
/// conformance inventory (`docs/conformance/inventory-fixture.json`, E80).
public enum InventoryRenderer {
    /// The entries' JSON, without a trailing newline.
    public static func json(_ entries: [InventoryEntry]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(entries)
    }
}
