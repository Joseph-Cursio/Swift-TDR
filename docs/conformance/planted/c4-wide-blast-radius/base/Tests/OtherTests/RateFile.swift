import Foundation

/// Reads a rate straight from the Core target's rates.txt in the source tree.
enum RateFile {
    struct Missing: Error {}

    static func rate(_ name: String, filePath: String = #filePath) throws -> Int {
        let root = URL(fileURLWithPath: filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Sources/Core/rates.txt"), encoding: .utf8)
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=")
            if parts.count == 2, parts[0] == name, let value = Int(parts[1]) {
                return value
            }
        }
        throw Missing()
    }
}
