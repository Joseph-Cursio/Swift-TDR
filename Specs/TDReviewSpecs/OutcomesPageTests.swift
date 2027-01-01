import Foundation
import Testing

/// Specs/OUTCOMES.md groups the features by what they let someone do. A new or renamed feature makes it stale without
/// a sign, so this reads both.
struct OutcomesPageTests {
    @Test
    func thePageListsEveryFeature() throws {
        let specs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let page = try String(contentsOf: specs.appendingPathComponent("OUTCOMES.md"), encoding: .utf8)
        let targets = page.components(separatedBy: "](").dropFirst().map { target in
            String(target.prefix { !")#".contains($0) })
        }
        let links = Set(targets.filter { $0.hasPrefix("Features/") })
        let files = try FileManager.default.subpathsOfDirectory(atPath: specs.path)
            .filter { $0.hasPrefix("Features/") && $0.hasSuffix(".feature") }
        try #require(!files.isEmpty, "No features found in \(specs.path)")
        for file in files {
            #expect(links.contains(file), "Specs/OUTCOMES.md doesn't list \(file)")
        }
        for link in links {
            #expect(files.contains(link), "Specs/OUTCOMES.md links to \(link), which isn't there")
        }
    }
}
