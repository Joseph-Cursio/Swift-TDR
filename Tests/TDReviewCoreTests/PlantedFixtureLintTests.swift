import Foundation
import Testing

/// The planted format checks reject what would make a fixture silently weaker (E96).
@Suite("Planted fixtures: the format checks reject weak keys (E96)")
struct PlantedFixtureLintTests {
    /// A fixture directory named `bad` holding `key` and a one-file base tree, in a temporary root.
    static func fixture(_ key: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-planted-lint-\(UUID().uuidString)")
            .appendingPathComponent("bad", isDirectory: true)
        let base = directory.appendingPathComponent("base/Sources/Lib")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try Data("public enum Lib {}\n".utf8).write(to: base.appendingPathComponent("Lib.swift"))
        let head = directory.appendingPathComponent("planted/head")
        try FileManager.default.createDirectory(at: head, withIntermediateDirectories: true)
        try Data("public enum Lib { case one }\n".utf8).write(to: head.appendingPathComponent("Lib.swift"))
        try Data(key.utf8).write(to: directory.appendingPathComponent("expect.json"))
        return directory
    }

    @Test("No control, an unknown key, an unknown rule, an M1-disabled expectation and a deny-listed word")
    func weakKey() throws {
        let directory = try Self.fixture("""
            {"format": 1, "id": "bad", "family": "N", "rules": ["N1"], "summary": "Looks good.",
             "variants": [{"name": "planted", "role": "planted", "describe": "d", "must_not_fires": ["N3"],
               "rows": [{"test": "LibTests/t()", "primary": "N1", "fires": ["C5", "N9"]}]}]}
            """)
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let problems = PlantedFixtureLint.problems(directory)
        #expect(problems.contains("planted: unknown key must_not_fires"))
        #expect(problems.contains("needs a planted and a control variant"))
        #expect(problems.contains("planted: unknown rule N9"))
        #expect(problems.contains("planted: expects C5, which M1 disables; list it under disabled"))
        #expect(problems.contains("N1: needs one variant that fires it and one that forbids it (or another level)"))
        #expect(problems.contains("deny-listed phrase \"looks good\" (FI-9)"))
    }

    @Test("An XCTest row may not expect a rule its channel cannot report (§12.10)")
    func xctestRow() throws {
        let directory = try Self.fixture("""
            {"format": 1, "id": "bad", "family": "U", "rules": ["U6"], "summary": "s",
             "variants": [{"name": "planted", "role": "planted", "describe": "d",
               "rows": [{"test": "LibTests/LibCase/testA", "primary": "U6", "framework": "xctest"}]},
               {"name": "control", "role": "control", "describe": "d", "delete_at_head": ["x"],
               "rows": [{"test": "LibTests/LibCase/testA", "must_not_fire": ["U6"]}]}]}
            """)
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        #expect(PlantedFixtureLint.problems(directory) == [
            "planted: LibTests/LibCase/testA expects U6, disabled for XCTest rows",
        ])
    }

    @Test("A known gap must list the mismatches it excuses, and a direction must be one CL-3 or SW-16b names")
    func gapAndDirection() throws {
        let directory = try Self.fixture("""
            {"format": 1, "id": "bad", "family": "M", "rules": ["M2"], "summary": "s",
             "variants": [{"name": "planted", "role": "planted", "describe": "d",
               "known_gap": {"requirement": "SW-16b", "reason": "r", "mismatches": []},
               "rows": [{"test": "LibTests/t()", "primary": "M2", "direction": "loose"}]},
               {"name": "control", "role": "control", "describe": "d", "delete_at_head": ["x"],
               "rows": [{"test": "LibTests/t()", "must_not_fire": ["M2"], "direction": "looser (domain)"}]}]}
            """)
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        #expect(PlantedFixtureLint.problems(directory) == [
            "planted: known_gap lists no mismatch, so it would excuse nothing",
            "planted: LibTests/t(): unknown direction loose",
        ])
    }
}
