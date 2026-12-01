import Foundation
@testable import RevidCore
import Testing

/// CF-1 (E57): `.revid.yml`'s core keys, and the errors a file revid cannot use raises, each with
/// its line.
@Suite("CF-1: parsing .revid.yml")
struct ConfigParsingTests {
    static func error(_ text: String) -> ConfigError? {
        do {
            _ = try RevidConfig.parse(text, origin: ".revid.yml at base 3f1c2ab")
            return nil
        } catch let error as ConfigError {
            return error
        } catch {
            return nil
        }
    }

    @Test("Every core key reads into its field")
    func everyKey() throws {
        let config = try RevidConfig.parse("""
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
        "", "# nothing yet\n", "---\n# revid configuration\n", "~\n", "null\n", "---\n...\n",
    ])
    func empty(_ text: String) throws {
        #expect(try RevidConfig.parse(text, origin: "x") == RevidConfig())
    }

    @Test("An unknown key is an error that names it, its line and the keys there are (CF-1)")
    func unknownKey() throws {
        let error = try #require(Self.error("tier: 1\nrepeats: 4\n"))
        #expect(error.line == 2)
        #expect(error.description.hasPrefix(".revid.yml at base 3f1c2ab, line 2: unknown key `repeats`"))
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

    @Test("A key set twice and broken YAML are errors; an alias reads as what it names")
    func structure() throws {
        let twice = try #require(Self.error("repeat: 3\ntier: 1\ntier: 2\n"))
        #expect(twice.message == "`tier` is set twice")
        #expect(twice.line != nil)
        let pinnedTwice = try #require(Self.error("pinned:\n  A: x\n  A: y\n"))
        #expect(pinnedTwice.message == "`A` is set twice")
        let aliased = try RevidConfig.parse("snapshots: &s [a]\ntest_support: *s\n", origin: "x")
        #expect(aliased.testSupport == ["a"])
        let broken = try #require(Self.error("tier: [1\n"))
        #expect(broken.message.hasPrefix("not valid YAML"))
    }
}
