import Foundation
import TDReviewCore
import Testing

/// EX-10, §12.6 (E102, #23) on a real package: each test reports the `Locale.current` and the 1234.5
/// sample its own test process sees, and both arms' fingerprints must give the same values, read by
/// the run's one locale probe. Builds and runs two arms, so it runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr fingerprint locale end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct LocaleFingerprintEndToEndTests {
    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Loc",
            platforms: [.macOS(.v14)],
            targets: [
                .target(name: "Loc"),
                .testTarget(name: "LocTests", dependencies: ["Loc"]),
                .testTarget(name: "LocXCTests", dependencies: ["Loc"]),
            ]
        )
        """

    static let code = "public enum Loc {\n    public static let name = \"loc\"\n}\n"

    static let tests = """
        import Foundation
        import Loc
        import Testing

        @Test func reportsLocale() {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            Issue.record("locale=\\(Locale.current.identifier)|sample=\\(formatter.string(from: 1234.5)!)|")
        }
        """

    static let xctests = """
        import Foundation
        import Loc
        import XCTest

        final class LocXCTests: XCTestCase {
            func testReportsLocale() {
                let formatter = NumberFormatter()
                formatter.numberStyle = .decimal
                XCTFail("locale=\\(Locale.current.identifier)|sample=\\(formatter.string(from: 1234.5)!)|")
            }
        }
        """

    /// E102's escape rule, copied: every scalar outside printable ASCII, and `"` and `\`, as `\u{XXXX}`.
    static func escaped(_ text: String) -> String {
        let pieces = text.unicodeScalars.map { scalar in
            if (0x20...0x7E).contains(scalar.value), scalar != "\"", scalar != "\\" {
                return String(scalar)
            }
            let hex = String(scalar.value, radix: 16, uppercase: true)
            return "\\u{" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex + "}"
        }
        return pieces.joined()
    }

    /// `name=` up to the next `|` in `message` (Swift Testing's comment is the issue's detail, XCTest's
    /// failure text its message).
    static func field(_ name: String, in message: String) -> String? {
        guard let start = message.range(of: name + "=") else {
            return nil
        }
        let rest = message[start.upperBound...]
        return rest.firstIndex(of: "|").map { String(rest[..<$0]) }
    }

    @Test("#23: both channels' test processes see the locale and sample both arms' fingerprints give")
    func fingerprintMatchesTheTests() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Sources/Loc/Loc.swift", Self.code)
        try fixture.write("Tests/LocTests/LocTests.swift", Self.tests)
        try fixture.write("Tests/LocXCTests/LocXCTests.swift", Self.xctests)
        let base = try fixture.commit("base")
        try fixture.write("Sources/Loc/Loc.swift", "// a production comment\n" + Self.code)
        let head = try fixture.commit("head")

        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head, "--tier", "0",
            "--format", "json",
        ])
        let json = try #require(
            try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any], "\(run.stderr)"
        )
        let header = try #require(json["header"] as? [String: Any])
        let warnings = header["warnings"] as? [String] ?? []
        #expect(!warnings.contains { $0.contains("locale probe") }, "\(warnings)")
        let arms = try #require(header["arms"] as? [[String: Any]])
        var locales: [String: String] = [:]
        for arm in arms {
            let fields = arm["fingerprint"] as? [[String: Any]] ?? []
            let name = try #require(arm["arm"] as? String)
            locales[name] = fields.first { $0["name"] as? String == "locale" }?["value"] as? String
        }
        let r00 = try #require(locales["R00"], "\(arms)")
        #expect(locales["R11"] == r00)

        let rows = try #require(json["rows"] as? [[String: Any]])
        for test in ["reportsLocale()", "testReportsLocale"] {
            let row = try #require(rows.first { ($0["id"] as? [String: Any])?["name"] as? String == test }, "\(test)")
            let cells = row["cells"] as? [String: [String: Any]] ?? [:]
            for arm in ["R00", "R11"] {
                let issues = cells[arm]?["issues"] as? [[String: Any]] ?? []
                let message = try #require(
                    issues.flatMap { [$0["message"] as? String ?? ""] + ($0["details"] as? [String] ?? []) }
                        .first { $0.contains("locale=") },
                    "\(test) \(arm): \(cells[arm] ?? [:])"
                )
                let identifier = try #require(Self.field("locale", in: message), "\(message)")
                let sample = try #require(Self.field("sample", in: message), "\(message)")
                let expected = "Locale.current=\(Self.escaped(identifier)); "
                    + "1234.5 formats as \"\(Self.escaped(sample))\""
                let locale = try #require(locales[arm])
                #expect(locale.hasPrefix(expected), "\(test) \(arm): \(locale) vs \(message)")
            }
        }
    }
}
