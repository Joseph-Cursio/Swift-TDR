/// EX-10: one source-control pin of a `Package.resolved` SwiftPM wrote (format 2 or 3).
struct ResolvedPin: Hashable, Sendable {
    let identity: String
    /// The URL or path the manifest names.
    let location: String
    var version: String?
    var branch: String?
    var revision: String

    /// How a header line names the pin: `dep 1.0.0`, `dep branch main (cf7151e)` or `dep revision cf7151e`.
    var displayText: String {
        let short = String(revision.prefix(7))
        if let version {
            return "\(identity) \(version)"
        }
        if let branch {
            return "\(identity) branch \(branch) (\(short))"
        }
        return "\(identity) revision \(short)"
    }
}
