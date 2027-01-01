import Foundation

/// EX-10: the `Package.resolved` at a package root, read and rewritten in place. Fields TD-Review
/// does not change (`originHash`, `kind`, `location`, the format version) are kept as SwiftPM
/// wrote them.
struct ResolvedFile {
    static let name = "Package.resolved"

    private var root: [String: Any]

    /// The file at `path`, or `nil` when it is absent or not a format 2 or 3 file.
    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["pins"] is [[String: Any]]
        else {
            return nil
        }
        root = object
    }

    /// The source-control pins, by identity (a registry or path dependency has none).
    var pins: [String: ResolvedPin] {
        var found: [String: ResolvedPin] = [:]
        for pin in root["pins"] as? [[String: Any]] ?? [] {
            let state = pin["state"] as? [String: Any] ?? [:]
            guard let identity = pin["identity"] as? String, let location = pin["location"] as? String,
                  let revision = state["revision"] as? String
            else {
                continue
            }
            found[identity] = ResolvedPin(
                identity: identity, location: location, version: state["version"] as? String,
                branch: state["branch"] as? String, revision: revision
            )
        }
        return found
    }

    /// Whether the file pins nothing at all.
    var isEmpty: Bool { (root["pins"] as? [[String: Any]] ?? []).isEmpty }

    /// Replaces the state of each pin in `updates` (by identity).
    mutating func update(_ updates: [String: ResolvedPin]) {
        let rewritten = (root["pins"] as? [[String: Any]] ?? []).map { pin -> [String: Any] in
            guard let identity = pin["identity"] as? String, let update = updates[identity] else {
                return pin
            }
            var state: [String: Any] = ["revision": update.revision]
            state["version"] = update.version
            state["branch"] = update.branch
            var changed = pin
            changed["state"] = state
            return changed
        }
        root["pins"] = rewritten
    }

    /// Writes the file to `path` with sorted keys (NFR-1).
    func write(to path: String) throws {
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: path))
    }
}
