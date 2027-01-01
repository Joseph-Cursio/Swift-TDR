import Foundation
@testable import TDReviewCore
import Testing

/// CF-1 (E57): `.td-review.yml`'s core keys, and the errors a file TD-Review cannot use raises, each with
/// its line.
@Suite("CF-1: parsing .td-review.yml")
struct ConfigParsingTests {
    static func error(_ text: String) -> ConfigError? {
        do {
            _ = try TDReviewConfig.parse(text, origin: ".td-review.yml at base 3f1c2ab")
            return nil
        } catch let error as ConfigError {
            return error
        } catch {
            return nil
        }
    }

    @Test("Every core key reads into its field")
    func everyKey() throws {
        let config = try TDReviewConfig.parse("""
            # CF-1's core keys
            test_support: [TestHelpers, Fixtures]
            snapshots:
              - "**/__Snapshots__/**"
              - Tests/Golden/*.txt
            known_flaky:
              - LibTests.ClockTests/expires()
            tier: 1
            repeat: 5
            watchdog: 90.5
            pinned:
              FEATURE_FLAG: "on"
              RETRIES: 0
            """, origin: "x")
        #expect(config.testSupport == ["TestHelpers", "Fixtures"])
        #expect(config.snapshots.map(\.text) == ["**/__Snapshots__/**", "Tests/Golden/*.txt"])
        #expect(config.knownFlaky == ["LibTests.ClockTests/expires()"])
        #expect(config.tier == 1)
        #expect(config.repetitions == 5)
        #expect(config.watchdog == 90.5)
        #expect(config.pinned == ["FEATURE_FLAG": "on", "RETRIES": "0"])
    }

    @Test("An empty file, comments only, a bare document marker or a null sets nothing", arguments: [
        "", "# nothing yet\n", "---\n# TD-Review configuration\n", "~\n", "null\n", "---\n...\n",
    ])
    func empty(_ text: String) throws {
        #expect(try TDReviewConfig.parse(text, origin: "x") == TDReviewConfig())
    }

    @Test("An unknown key is an error that names it, its line and the keys there are (CF-1)")
    func unknownKey() throws {
        let error = try #require(Self.error("tier: 1\nrepeats: 4\n"))
        #expect(error.line == 2)
        #expect(error.description.hasPrefix(".td-review.yml at base 3f1c2ab, line 2: unknown key `repeats`"))
        #expect(error.description.contains("`known_flaky`, `pinned`, `repeat`"))
    }

    @Test("Wrong types and values out of range name the key and the line", arguments: [
        ("tier: two", 1, "`tier` must be a whole number from 0 to 2"),
        ("tier: 3", 1, "`tier` must be a whole number from 0 to 2"),
        ("repeat: 0", 1, "`repeat` must be a whole number from 1 to 100"),
        ("watchdog: -5", 1, "`watchdog` must be a positive number of seconds"),
        ("watchdog: .inf", 1, "`watchdog` must be a positive number of seconds"),
        ("snapshots: \"*.png\"", 1, "`snapshots` must be a list"),
        ("known_flaky:\n  - \"\"", 2, "expected a string in `known_flaky`, found an empty value"),
        ("test_support:\n  - [A, B]", 2, "expected a string in `test_support`, found a list"),
        ("pinned: [A]", 1, "`pinned` must be a mapping of variable names to values"),
        ("pinned:\n  1BAD: x", 2, "`1BAD` is not a variable name"),
        ("pinned:\n  A-B: x", 2, "`A-B` is not a variable name"),
        ("pinned:\n  A: [x]", 2, "expected a value for `A`, found a list"),
        ("- tier", 1, "the file must be a mapping of keys to values"),
    ])
    func badValues(_ text: String, _ line: Int, _ message: String) throws {
        let error = try #require(Self.error(text))
        #expect(error.line == line, "\(error)")
        #expect(error.message.hasPrefix(message), "\(error)")
    }

    @Test("A key set twice is an error that names the repeat's line, not the first use's (E57)", arguments: [
        ("repeat: 3\ntier: 1\ntier: 2\n", "tier", 3),
        ("tier: 1\nrepeat: 3\ntier: 2\ntier: 0\n", "tier", 3),
        ("tier: 1\nwatchdog: 9\nwatchdog: 8\ntier: 2\n", "watchdog", 3),
        ("pinned:\n  A: x\n  A: y\n", "A", 3),
        ("pinned: {A: x,\n  B: y,\n  A: z}\n", "A", 3),
        ("tier: 1\ntier: 2\npinned:\n  A: x\n  A: y\n", "tier", 2),
        ("# é 🙂\ntier: 1\n\"tier\": 2\n", "tier", 3),
        ("'tier': 1\ntier: 2\n", "tier", 2),
        ("tier: 1\r\nrepeat: 3\r\ntier: 2\r\n", "tier", 3),
        ("known_flaky: [é🙂]\npinned: {é: x, A: y,\n  A: z}\n", "A", 3),
        ("teir: 1\nteir: 2\n", "teir", 2),
        ("r: 1\rr: 2\n", "r", 2),
    ])
    func repeatedKey(_ text: String, _ key: String, _ line: Int) throws {
        let error = try #require(Self.error(text))
        #expect(error.message == "`\(key)` is set twice")
        #expect(error.line == line)
    }

    @Test("A repeat that can't be told from the text leaves the first use's line", arguments: [
        ("tier: 1\nrepeat: 3\n\"ti\\x65r\": 2\n", 3),
        ("\"ti\\x65r\": 1\nrepeat: 3\ntier: 2\n", 1),
        ("&a tier: 1\nrepeat: 3\ntier: 2\n", 1),
        ("known_flaky: [{A: x,\n  A: y}]\n", 1),
        ("tier: 1\ntier: 2\nrepeat: [3\n", nil),
        (String(repeating: "tier: 1\n", count: 300), 1),
    ])
    func untellableRepeat(_ text: String, _ line: Int?) throws {
        #expect(try #require(Self.error(text)).line == line)
    }

    @Test("Broken YAML is an error; an alias reads as what it names")
    func structure() throws {
        let aliased = try TDReviewConfig.parse("snapshots: &s [a]\ntest_support: *s\n", origin: "x")
        #expect(aliased.testSupport == ["a"])
        let broken = try #require(Self.error("tier: [1\n"))
        #expect(broken.message.hasPrefix("not valid YAML"))
    }
}
