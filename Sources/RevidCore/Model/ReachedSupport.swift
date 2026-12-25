/// D9 (#42): one support declaration a test reaches, resolved from where the test is declared. The profile lists them
/// on an ``InventoryEntry``; ``SupportReachChange`` compares a matched test's two lists. Where the declaration sits is
/// left out of the comparison, so ``file`` only says where to look.
public struct ReachedSupport: Hashable, Sendable, Codable {
    public var file: String
    /// The declaration's normalised text, as ``SupportItem/text``.
    public var text: String

    public init(file: String, text: String) {
        self.file = file
        self.text = text
    }
}
