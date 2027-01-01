@testable import TDReviewCore
import Testing

/// CF-3 (E58): command line over config over profile defaults, with each value's source.
@Suite("CF-3: precedence and sources")
struct ResolvedConfigTests {
    static let file = ConfigFile.base(path: ".td-review.yml", commit: "3f1c2ab4d5e6")

    @Test("Each scalar takes the command line's value, else the file's, else the profile's default")
    func precedence() {
        let config = TDReviewConfig(tier: 1, repetitions: 5)
        let resolved = ResolvedConfig(
            commandLine: ResolvedConfig.CommandLine(tier: 0), config: config, file: Self.file
        )
        #expect(resolved.tier == 0)
        #expect(resolved.repetitions == 5)
        #expect(resolved.watchdog == 120)
        let sources = Dictionary(uniqueKeysWithValues: resolved.entries.map { ($0.key, $0.source) })
        #expect(sources["tier"] == "command line (--tier)")
        #expect(sources["repeat"] == ".td-review.yml at base 3f1c2ab")
        #expect(sources["watchdog"] == "profile default")
        #expect(sources["known_flaky"] == "profile default")
    }

    @Test("The header lists every key, in key order, with its value and source; lists join, empties read none")
    func lines() {
        let config = TDReviewConfig(
            snapshots: [GlobPattern("**/__Snapshots__/**")], knownFlaky: ["A.S/t()", "B.S/u()"], watchdog: 90.5,
            pinned: ["B": "2", "A": "1"]
        )
        let report = ResolvedConfig(commandLine: .init(), config: config, file: Self.file).report
        #expect(report.entries.map(\.key) == TDReviewConfig.keys)
        #expect(report.lines == [
            "config (CF-1, CF-3): .td-review.yml at base 3f1c2ab; command line > config > profile defaults",
            "  known_flaky: A.S/t(), B.S/u() (.td-review.yml at base 3f1c2ab)",
            "  pinned: A=1, B=2 (.td-review.yml at base 3f1c2ab)",
            "  repeat: 3 (profile default)",
            "  snapshots: **/__Snapshots__/** (.td-review.yml at base 3f1c2ab)",
            "  test_support: none (profile default)",
            "  tier: 2 (profile default)",
            "  watchdog: 90.5 (.td-review.yml at base 3f1c2ab)",
        ])
    }

    @Test("A --config file names its path once; its keys read --config")
    func explicitFile() {
        let report = ResolvedConfig(
            commandLine: .init(), config: TDReviewConfig(tier: 1), file: .explicit(path: "ci/td-review.yml")
        ).report
        #expect(report.file == "ci/td-review.yml (--config)")
        #expect(report.entries.first { $0.key == "tier" }?.source == "--config")
        let none = ConfigFile.none(path: "Pkg/.td-review.yml", commit: "abcdef123456")
        #expect(none.label == "no Pkg/.td-review.yml at base abcdef1")
    }
}
