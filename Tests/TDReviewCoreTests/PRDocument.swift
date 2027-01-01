import Foundation
import Testing

/// What the acceptance tests read from `td-review pr --format json` (RP-5's document): the headline
/// counts and, per row, its verdict, cells and links.
struct PRDocument {
    var rows: [PRDocumentRow]
    var changed: Int?
    var held: Int?
    var discriminating: Int?

    init(_ json: String) throws {
        let document = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let headline = document["headline"] as? [String: Any]
        changed = headline?["changed"] as? Int
        held = headline?["held"] as? Int
        discriminating = headline?["discriminating"] as? Int
        let rawRows = try #require(document["rows"] as? [[String: Any]])
        rows = rawRows.map { row in
            let verdict = row["verdict"] as? [String: Any]
            let cells = row["cells"] as? [String: [String: Any]] ?? [:]
            let links = (verdict?["links"] as? [[String: Any]] ?? []).compactMap { link -> PRDocumentRow.Link? in
                guard let hunk = link["hunk"] as? [String: Any], let path = hunk["path"] as? String,
                      let method = link["link"] as? String else {
                    return nil
                }
                return PRDocumentRow.Link(path: path, method: method)
            }
            return PRDocumentRow(
                name: (row["id"] as? [String: Any])?["name"] as? String ?? "",
                changeClass: row["class"] as? String ?? "",
                primary: verdict?["primary"] as? String,
                level: verdict?["level"] as? String,
                countsInK: verdict?["counts_in_k"] as? Bool ?? false,
                labels: cells.compactMapValues { $0["label"] as? String },
                links: links
            )
        }
    }

    /// The row whose test is named `name`.
    func row(_ name: String) throws -> PRDocumentRow {
        try #require(rows.first { $0.name == name }, "no row \(name) in \(rows.map(\.name))")
    }
}
