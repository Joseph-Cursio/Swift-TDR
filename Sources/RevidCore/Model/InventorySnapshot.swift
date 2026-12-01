/// Everything the profile's static inventory reports for one revision.
public struct InventorySnapshot: Hashable, Sendable, Codable {
    /// Tests, with collisions already resolved (ID-3).
    public var entries: [InventoryEntry]
    /// Functions that look like tests but are not discovered (D6). Used to tell
    /// "no longer discoverable" (Silenced) apart from Dropped.
    public var undiscovered: [UndiscoveredFunction]
    /// Non-test code in test-target files (D9).
    public var supportItems: [SupportItem]
    /// Assumptions the profile made that a reader should know about (NFR-23), e.g. D21's
    /// XCTest superclass assumption. The classifier adds them to the disclosures, deduplicated.
    public var notes: [String]

    public init(
        entries: [InventoryEntry] = [],
        undiscovered: [UndiscoveredFunction] = [],
        supportItems: [SupportItem] = [],
        notes: [String] = []
    ) {
        self.entries = entries
        self.undiscovered = undiscovered
        self.supportItems = supportItems
        self.notes = notes
    }
}
