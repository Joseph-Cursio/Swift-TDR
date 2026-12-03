import Foundation

/// A draw's `screen.json`.
public extension CorpusStore {
    /// `draws/<name>/screen.json`, or nil when the draw has not been screened.
    func readScreen(_ name: String) throws -> ScreenDocument? {
        let url = drawFile(name, "screen.json")
        guard exists(url) else {
            return nil
        }
        return try readJSON(ScreenDocument.self, from: url)
    }

    /// Writes `draws/<name>/screen.json`.
    func writeScreen(_ screen: ScreenDocument) throws {
        try writeJSON(screen, to: drawFile(screen.name, "screen.json"))
    }
}
