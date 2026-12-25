/// E106 (#48): the texts of what one revision's test targets declare, so that a helper the other revision has can be
/// told to be new or edited.
struct DeclaredTexts {
    private let texts: Set<String>
    /// The hashes of the folded assertion helpers' texts, which are no support items.
    private let foldedHashes: Set<String>

    init(_ snapshot: InventorySnapshot) {
        texts = Set(snapshot.supportItems.map(\.text))
        foldedHashes = Set(snapshot.entries.flatMap { $0.fold?.helpers ?? [] }.map(\.textHash))
    }

    func contains(_ text: String) -> Bool {
        texts.contains(text) || (!foldedHashes.isEmpty && foldedHashes.contains(ContentHash.sha256(text)))
    }
}
