/// One row of `td-review pr`'s JSON as the acceptance tests read it: verdict, cells and links.
struct PRDocumentRow: CustomStringConvertible {
    /// A link of the row's verdict: the hunk's path and how it links.
    struct Link {
        var path: String
        var method: String
    }

    var name: String
    var changeClass: String
    var primary: String?
    var level: String?
    var countsInK: Bool
    var labels: [String: String]
    var links: [Link]

    func cell(_ arm: String) -> String? {
        labels[arm]
    }

    var description: String {
        "\(name) \(changeClass) \(primary ?? "-") \(level ?? "-") \(labels.sorted { $0.key < $1.key })"
    }
}
