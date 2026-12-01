/// TQ-6: the part of the report that leads.
public enum LeadView: String, CaseIterable, Hashable, Sendable, Codable {
    /// RP-3's per-test table.
    case table
    /// WL-4's hunk view.
    case hunks
}
