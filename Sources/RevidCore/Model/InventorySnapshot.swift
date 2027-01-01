/// Everything the profile's static inventory reports for one revision.
public struct InventorySnapshot: Hashable, Sendable, Codable {
    /// Tests, with collisions already resolved (ID-3).
    public var entries: [InventoryEntry]
    /// Functions that look like tests but are not discovered (D6). Used to tell
    /// "no longer discoverable" (Silenced) apart from Dropped.
    public var undiscovered: [UndiscoveredFunction]
    /// Functions that would be tests, or ``undiscovered`` ones, if their type were still a test class or
    /// their file still built (D6). Only D6's pass reads them: this revision's targets do not declare the
    /// files' code, so support analysis (D9) must not see it here.
    public var unbuilt: [UndiscoveredFunction]
    /// Non-test code in test-target files (D9).
    public var supportItems: [SupportItem]
    /// Assumptions the profile made that a reader should know about (NFR-23), e.g. D21's
    /// XCTest superclass assumption. The classifier adds them to the disclosures, deduplicated.
    public var notes: [String]
    /// E146: what each test-target file imports, by path. Read only by classification, and never encoded.
    public var imports: [String: [FileImport]] = [:]

    private enum CodingKeys: String, CodingKey {
        case entries, undiscovered, unbuilt, supportItems, notes
    }

    public init(
        entries: [InventoryEntry] = [],
        undiscovered: [UndiscoveredFunction] = [],
        unbuilt: [UndiscoveredFunction] = [],
        supportItems: [SupportItem] = [],
        notes: [String] = []
    ) {
        self.entries = entries
        self.undiscovered = undiscovered
        self.unbuilt = unbuilt
        self.supportItems = supportItems
        self.notes = notes
    }
}
