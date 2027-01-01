import Foundation
import TDReviewCore

/// SW-1's note, §12.10: the swift-property-based pin an arm's workspace resolved, read from the
/// `Package.resolved` SwiftPM left in it (the committed file, or the one the build wrote).
///
/// swift-property-based 1.0.0 through 2.0.1 (and `main` at `cf7151e`), on Swift 6.2 and later,
/// drops an error thrown from a `propertyCheck` body, so the row reads PASS. A pin with no
/// version (a branch or a bare revision) counts as affected: the defect is still open upstream.
struct PropertyBasedPin: Equatable, Sendable {
    /// The package identity SwiftPM gives the library.
    static let identity = "swift-property-based"

    var version: String?
    var branch: String?
    var revision: String?

    /// SW-1: whether this pin is in the affected range (1.0.0 through 2.0.1, or no version).
    /// A version that does not parse counts as affected.
    var isAffected: Bool {
        guard let version else {
            return true
        }
        guard let triple = Self.triple(version) else {
            return true
        }
        return !triple.lexicographicallyPrecedes([1, 0, 0]) && ![2, 0, 1].lexicographicallyPrecedes(triple)
    }

    /// The pin as the disclosure names it: `2.0.1`, `branch main (cf7151e)` or `revision cf7151e`.
    var displayText: String {
        let short = revision.map { String($0.prefix(7)) }
        if let version {
            return version
        }
        if let branch {
            return "branch \(branch)" + (short.map { " (\($0))" } ?? "")
        }
        return short.map { "revision \($0)" } ?? "unknown version"
    }

    /// The swift-property-based pin in a `Package.resolved` file (format 1, 2 or 3), or `nil`
    /// when the file pins no such package or does not parse.
    static func read(resolvedFile data: Data) -> Self? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let object = root["object"] as? [String: Any]
        let pins = (root["pins"] ?? object?["pins"]) as? [[String: Any]] ?? []
        for pin in pins where matches(pin) {
            let state = pin["state"] as? [String: Any] ?? [:]
            return Self(
                version: state["version"] as? String,
                branch: state["branch"] as? String,
                revision: state["revision"] as? String
            )
        }
        return nil
    }

    /// The pin in the workspace's `Package.resolved` at `packageRoot`, if any.
    static func read(packageRoot: String) -> Self? {
        let path = FilePath.join(packageRoot, "Package.resolved")
        return FileManager.default.contents(atPath: path).flatMap { read(resolvedFile: $0) }
    }

    /// SW-1's note, §12.10: one header line when a row carries `randomised-inputs`, the toolchain
    /// is Swift 6.2 or later and a workspace resolved an affected pin. Revisions in fixed order
    /// (base, head; NFR-1); one text names both when they agree.
    static func disclosure(pins: [Revision: Self], anyRandomised: Bool, toolchain: String) -> String? {
        guard anyRandomised, isAffectedToolchain(toolchain) else {
            return nil
        }
        let affected = Revision.allCases.compactMap { revision in
            pins[revision].flatMap { $0.isAffected ? (revision, $0.displayText) : nil }
        }
        guard !affected.isEmpty else {
            return nil
        }
        let named: String
        if Set(affected.map(\.1)).count == 1 {
            named = "\(affected[0].1) (\(affected.map(\.0.rawValue).joined(separator: " and ")))"
        } else {
            named = affected.map { "\($0.1) (\($0.0.rawValue))" }.joined(separator: ", ")
        }
        return "\(identity) \(named): an error thrown inside a propertyCheck body is dropped "
            + "(1.0.0–2.0.1 on Swift 6.2+), so a randomised row can read PASS; only a recorded failure "
            + "counts (SW-1, §12.10)"
    }

    /// Swift 6.2 or later; a version line that does not parse counts as affected.
    static func isAffectedToolchain(_ toolchain: String) -> Bool {
        guard let majorMinor = SwiftToolchain.majorMinor(toolchain), let triple = triple(majorMinor) else {
            return true
        }
        return !triple.lexicographicallyPrecedes([6, 2])
    }

    /// `1.2.3` → `[1, 2, 3]`, missing parts as 0; a pre-release or build suffix is ignored.
    static func triple(_ version: String) -> [Int]? {
        let core = version.prefix { $0 != "-" && $0 != "+" }
        let parts = core.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.count <= 3, parts.allSatisfy({ $0 != nil }) else {
            return nil
        }
        return Array((parts.compactMap(\.self) + [0, 0, 0]).prefix(3))
    }

    /// Whether `pin` names swift-property-based: by `identity` (formats 2 and 3, a registry
    /// identity ending in `.swift-property-based` included), else by its URL's last component.
    private static func matches(_ pin: [String: Any]) -> Bool {
        if let name = (pin["identity"] as? String)?.lowercased() {
            return name == identity || name.hasSuffix(".\(identity)")
        }
        let location = (pin["location"] ?? pin["repositoryURL"]) as? String ?? ""
        var last = location.split(separator: "/").last.map { String($0).lowercased() } ?? ""
        if last.hasSuffix(".git") {
            last.removeLast(4)
        }
        return last == identity
    }
}
