/// Who produced a cell or an evidence item (NO-5). v1's matrix emits only ``author``.
public enum Provenance: String, CaseIterable, Hashable, Sendable, Codable {
    /// The author's own test, run as written.
    case author
    /// Evidence the tool synthesised (NG-3). Never emitted in v1.
    case toolGenerated = "tool-generated"
}
