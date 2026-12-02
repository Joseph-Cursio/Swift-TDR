import Foundation

public enum Rates {
    /// The named rates in percent, read from the bundled rates.txt.
    public static func table() -> [String: Int] {
        guard let url = Bundle.module.url(forResource: "rates", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return [:]
        }
        var table: [String: Int] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=")
            if parts.count == 2, let value = Int(parts[1]) {
                table[String(parts[0])] = value
            }
        }
        return table
    }
}
