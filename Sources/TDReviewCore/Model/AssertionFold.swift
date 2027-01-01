/// E106 (CL-3): the assertion helpers a test's body includes for its modification class, and
/// the facts and hash of that composite body. Set only by classification, which decides the fold
/// from both revisions; ID-1's inventory (`td-review inventory`) never carries it.
public struct AssertionFold: Hashable, Sendable, Codable {
    /// Sorted by name (NFR-1), each helper once however often the test calls it.
    public var helpers: [FoldedHelper]
    /// SHA-256 over the test's own ``InventoryEntry/bodyHash`` and every helper's spelled name and
    /// declaration text: a change to any of them makes the row Modified (CL-3).
    public var hash: String
    /// CL-3's facts of the composite body: the helpers' declarations, then the test's statements.
    public var body: BodyFacts
    /// The helpers' silence markers (D4), which ``InventoryEntry/silenceMarkers`` holds beside the test's own.
    public var silenceMarkers: [String]
    /// E139: the other functions of the test target that hold an assertion and that the test names. A statement that
    /// calls one is an assertion in ``body``.
    public var assertingFunctions: [String: AssertingFunction] = [:]

    public init(helpers: [FoldedHelper], hash: String, body: BodyFacts, silenceMarkers: [String] = []) {
        self.helpers = helpers.sorted { $0.name < $1.name }
        self.hash = hash
        self.body = body
        self.silenceMarkers = silenceMarkers
    }
}
