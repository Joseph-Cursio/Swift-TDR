import Foundation

/// The phrases Specs/STEPS.md lists, read from its tables.
struct StepVocabulary {
    /// The phrases of each `### Given`, `### When` and `### Then` table, without the keyword.
    let phrases: [String: [String]]

    /// Reads the tables under `## Steps the features use now`. A row's first code span is its phrase.
    init(markdown: String) {
        var found: [String: [String]] = [:]
        var isCurrent = false
        var keyword: String?
        for line in markdown.split(separator: "\n").map(String.init) {
            if line.hasPrefix("## ") {
                isCurrent = line == "## Steps the features use now"
                keyword = nil
            } else if line.hasPrefix("### ") {
                keyword = String(line.dropFirst(4))
            } else if isCurrent, let keyword, line.hasPrefix("| `\(keyword) ") {
                let phrase = line.dropFirst("| `\(keyword) ".count).prefix { $0 != "`" }
                found[keyword, default: []].append(String(phrase))
            }
        }
        phrases = found
    }

    /// Specs/STEPS.md of this checkout.
    static func read() throws -> Self {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("STEPS.md")
        return Self(markdown: try String(contentsOf: file, encoding: .utf8))
    }
}
