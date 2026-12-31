/// E125: the headline's line on shared test code and test data that changed. It states a fact and judges nothing.
enum SupportFilesRenderer {
    /// At most this many files are named per kind of change; every row's `support_causes` in the JSON has them all.
    static let cap = 3

    /// `Test support changed: Helpers.swift (6 tests may use it) · added: Mocks.swift (6 tests may use it)`; `nil`
    /// when no such file changed. `name` spells a file's name, which is repository text (NFR-14): a
    /// code span in the comment, quoted in the terminal (D22).
    static func line(_ files: [SupportFileChange], name: (String) -> String) -> String? {
        let kinds: [(change: ChangedPath.Change, word: String)] = [
            (.modified, "changed"), (.added, "added"), (.deleted, "removed"),
        ]
        let segments = kinds.compactMap { kind -> String? in
            let ofKind = files.filter { $0.change == kind.change }
            guard !ofKind.isEmpty else {
                return nil
            }
            let named = ofKind.prefix(cap).map { "\(name($0.name)) (\(use($0)))" }.joined(separator: ", ")
            let more = ofKind.count > cap ? " +\(ofKind.count - cap) more" : ""
            return "\(kind.word): \(named)\(more)"
        }
        return segments.isEmpty ? nil : "Test support " + segments.joined(separator: " · ")
    }

    private static func use(_ file: SupportFileChange) -> String {
        "\(file.tests) \(file.tests == 1 ? "test" : "tests") may \(file.change == .deleted ? "have used" : "use") it"
    }
}
