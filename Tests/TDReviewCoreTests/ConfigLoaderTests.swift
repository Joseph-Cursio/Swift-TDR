import Foundation
@testable import TDReviewCore
import Testing

/// E57: the configuration comes from the base commit's tree, so a PR cannot loosen the evidence
/// about itself; `--config` names a file instead. CF-1, CF-3 through the `td-review` binary.
@Suite("CF-1, CF-3: where .td-review.yml comes from, and the commands that read it")
struct ConfigLoaderTests {
    static let package = """
        // swift-tools-version:6.0
        import PackageDescription
        let package = Package(
            name: "Lib",
            products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [
                .target(name: "Lib"),
                .testTarget(name: "LibTests", dependencies: ["Lib"]),
                .testTarget(name: "OtherTests", dependencies: ["Lib"]),
            ]
        )
        """

    /// A package with one test; `config` is the base commit's `.td-review.yml`, if any.
    static func basePackage(_ fixture: GitFixture, config: String?) throws -> String {
        try fixture.write("Package.swift", package)
        try fixture.write("Sources/Lib/Lib.swift", "public func one() -> Int { 1 }\n")
        try fixture.write("Tests/LibTests/T.swift", """
            import Testing
            @testable import Lib
            @Test func isOne() { #expect(one() == 1) }
            """)
        try fixture.write("Tests/OtherTests/O.swift", """
            import Testing
            @testable import Lib
            @Test func stillOne() { #expect(one() == 1) }
            """)
        try fixture.write("Snapshots/one.txt", "1\n")
        if let config {
            try fixture.write(".td-review.yml", config)
        }
        return try fixture.commit("base")
    }

    @Test("The base commit's file is read; a head edit to it is a warning, not a value")
    func baseFile() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.basePackage(fixture, config: "tier: 1\n")
        try fixture.write(".td-review.yml", "tier: 0\nknown_flaky: [LibTests/isOne()]\n")
        let head = try fixture.commit("head")
        let loaded = try ConfigLoader.load(
            repository: fixture.repository, base: base, head: head, packagePrefix: "", explicitPath: nil
        )
        #expect(loaded.config.tier == 1)
        #expect(loaded.config.knownFlaky.isEmpty)
        #expect(loaded.knownFlakyChange == KnownFlakyChange(added: ["LibTests/isOne()"]))
        #expect(loaded.file == .base(path: ".td-review.yml", commit: base))
        #expect(loaded.warnings == [
            "the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is "
                + "merged, or now with --config",
        ])
    }

    @Test("No file at base reads as defaults; --config reads the named file; errors name where the file is")
    func otherSources() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.basePackage(fixture, config: nil)
        let none = try ConfigLoader.load(
            repository: fixture.repository, base: base, head: base, packagePrefix: "", explicitPath: nil
        )
        #expect(none.config == TDReviewConfig())
        #expect(none.file == .none(path: ".td-review.yml", commit: base))
        #expect(none.warnings.isEmpty)

        let local = fixture.root.appendingPathComponent("local.yml").path
        try "repeat: 7\n".write(toFile: local, atomically: true, encoding: .utf8)
        let explicit = try ConfigLoader.load(
            repository: fixture.repository, base: base, head: base, packagePrefix: "", explicitPath: local
        )
        #expect(explicit.config.repetitions == 7)
        #expect(explicit.file == .explicit(path: local))

        try fixture.write(".td-review.yml", "tier: 9\n")
        let broken = try fixture.commit("broken")
        #expect(throws: ConfigError(
            origin: ".td-review.yml at base \(broken.prefix(7))", message: "`tier` must be a whole number from 0 to 2",
            line: 1
        )) {
            try ConfigLoader.load(
                repository: fixture.repository, base: broken, head: broken, packagePrefix: "", explicitPath: nil
            )
        }
        try fixture.write(".td-review.yml", Data([0xFF, 0xFE, 0x00]))
        let binary = try fixture.commit("binary")
        let notUTF8 = ConfigError(
            origin: ".td-review.yml at base \(binary.prefix(7))", message: "the file is not UTF-8"
        )
        #expect(throws: notUTF8) {
            try ConfigLoader.load(
                repository: fixture.repository, base: binary, head: binary, packagePrefix: "", explicitPath: nil
            )
        }
    }

    @Test("The file's former name stops the run at the base commit, and gets a warning where the PR leaves only it")
    func formerName() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.basePackage(fixture, config: nil)
        try fixture.write(".revid.yml", "tier: 1\n")
        let former = try fixture.commit("former name")
        func load(_ base: String, _ head: String) throws -> ConfigLoader.Loaded {
            try ConfigLoader.load(
                repository: fixture.repository, base: base, head: head, packagePrefix: "", explicitPath: nil
            )
        }
        let added = try load(base, former)
        #expect(added.config == TDReviewConfig())
        #expect(added.warnings == [
            "the PR leaves .revid.yml and no .td-review.yml: once it is merged, TD-Review stops until the file is "
                + "renamed to .td-review.yml",
        ])
        let stop = #expect(throws: ConfigError.self) { try load(former, former) }
        #expect(stop?.origin == ".revid.yml at base \(former.prefix(7))")
        #expect(stop?.message.contains("is now .td-review.yml") == true)

        try fixture.write(".td-review.yml", "tier: 0\n")
        let both = try fixture.commit("both names")
        #expect(try load(both, both).config.tier == 0)
        #expect(throws: ConfigError.self) { try load(former, both) }
        let back = try load(both, former)
        #expect(back.config.tier == 0)
        #expect(back.warnings.count == 2)
        #expect(back.warnings.contains { $0.hasPrefix("the PR leaves .revid.yml and no .td-review.yml") })
        #expect(try load(both, both).warnings.isEmpty)
    }

    @Test("A file the PR adds or deletes: the base commit decides (none, or its values), with the warning")
    func addedOrDeleted() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.basePackage(fixture, config: nil)
        try fixture.write(".td-review.yml", "known_flaky: [LibTests/isOne()]\n")
        let added = try fixture.commit("adds its own list")
        let fromAdded = try ConfigLoader.load(
            repository: fixture.repository, base: base, head: added, packagePrefix: "", explicitPath: nil
        )
        #expect(fromAdded.config == TDReviewConfig())
        #expect(fromAdded.file == .none(path: ".td-review.yml", commit: base))
        #expect(fromAdded.warnings.count == 1)
        #expect(fromAdded.knownFlakyChange == KnownFlakyChange(added: ["LibTests/isOne()"]))
        try fixture.delete(".td-review.yml")
        let deleted = try fixture.commit("deletes it")
        let fromDeleted = try ConfigLoader.load(
            repository: fixture.repository, base: added, head: deleted, packagePrefix: "", explicitPath: nil
        )
        #expect(fromDeleted.config.knownFlaky == ["LibTests/isOne()"])
        #expect(fromDeleted.warnings.count == 1)
        #expect(fromDeleted.knownFlakyChange == KnownFlakyChange(
            removed: ["LibTests/isOne()"], listed: ["LibTests/isOne()"]
        ))
        let missing = fixture.root.appendingPathComponent("missing.yml").path
        #expect(throws: ConfigError(origin: "\(missing) (--config)", message: "cannot read the file")) {
            try ConfigLoader.load(
                repository: fixture.repository, base: base, head: base, packagePrefix: "", explicitPath: missing
            )
        }
    }

    @Test("In a package below the repository root, the file sits at the package root")
    func packagePrefix() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/.td-review.yml", "watchdog: 30\n")
        try fixture.write(".td-review.yml", "watchdog: 999\n")
        let base = try fixture.commit("base")
        let loaded = try ConfigLoader.load(
            repository: fixture.repository, base: base, head: base, packagePrefix: "Pkg", explicitPath: nil
        )
        #expect(loaded.config.watchdog == 30)
        #expect(loaded.file.label == "Pkg/.td-review.yml at base \(base.prefix(7))")
    }

    @Test("td-review config --explain shows each value's source; a bad file exits 2 naming its line")
    func configCommand() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.basePackage(fixture, config: "repeat: 5\nsnapshots: [\"Snapshots/**\"]\n")
        let path = fixture.root.path
        let explain = try CLIRun.tdReview([
            "config", "--package-path", path, "--base", base, "--head", base, "--explain", "--tier", "0",
        ])
        #expect(explain.status == 0, "\(explain.stderr)")
        #expect(explain.stdout.contains("  repeat: 5 (.td-review.yml at base \(base.prefix(7)))\n"))
        #expect(explain.stdout.contains("  tier: 0 (command line (--tier))\n"))
        #expect(explain.stdout.contains("  watchdog: 120 (profile default)\n"))
        let plain = try CLIRun.tdReview(["config", "--package-path", path, "--base", base, "--head", base])
        #expect(plain.stdout.contains("repeat: 5\nsnapshots: [Snapshots/**]\ntest_support: []\ntier: 2\n"))

        try fixture.write(".td-review.yml", "repeat: 5\nwatchdgo: 3\n")
        let broken = try fixture.commit("typo")
        try fixture.write("README.md", "x")
        let head = try fixture.commit("later")
        for command in [["config"], ["classify"], ["pr"]] {
            let run = try CLIRun.tdReview(command + ["--package-path", path, "--base", broken, "--head", head])
            #expect(run.status == ExitStatus.usageOrConfigError.rawValue, "\(command): \(run.stderr)")
            #expect(run.stderr.contains("line 2: unknown key `watchdgo`"), "\(command): \(run.stderr)")
        }
    }

    @Test("pinned cannot set a variable TD-Review sets itself (E61)")
    func reservedPin() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.basePackage(fixture, config: "pinned:\n  TZ: Europe/Paris\n")
        let run = try CLIRun.tdReview(["config", "--package-path", fixture.root.path, "--base", base, "--head", base])
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stderr.contains("`pinned` cannot set TZ: TD-Review sets it in every test process (EX-11)"))
    }

    @Test("td-review classify: a declared snapshot outside the test tree is resource/snapshot and marks the tests")
    func classifySnapshot() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.basePackage(fixture, config: "snapshots: [\"Snapshots/**\"]\n")
        try fixture.write("Snapshots/one.txt", "one\n")
        let head = try fixture.commit("rerecord")
        let run = try CLIRun.tdReview([
            "classify", "--package-path", fixture.root.path, "--base", base, "--head", head, "--format", "json",
        ])
        #expect(run.status == 0, "\(run.stderr)")
        let json = try #require(try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any])
        let result = try #require(json["result"] as? [String: Any])
        let paths = try #require(result["changedPaths"] as? [[String: Any]])
        let snapshot = try #require(paths.first { $0["path"] as? String == "Snapshots/one.txt" })
        #expect(snapshot["pathClass"] as? String == "resource/snapshot", "\(snapshot)")
        #expect(snapshot["dependentTestModules"] as? [String] == ["LibTests", "OtherTests"], "\(snapshot)")
        let rows = try #require(result["rows"] as? [[String: Any]])
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { "\($0)".contains("support-affected") }, "\(rows)")
        #expect(run.stdout.contains(ClassificationDisclosures.snapshotChanges))
        #expect(run.stdout.contains("config (CF-1, CF-3): .td-review.yml at base \(base.prefix(7)); "
            + "test_support: none; snapshots: Snapshots/**"))

        let empty = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-\(UUID().uuidString).yml")
        try Data().write(to: empty)
        defer { try? FileManager.default.removeItem(at: empty) }
        let without = try CLIRun.tdReview([
            "classify", "--package-path", fixture.root.path, "--base", base, "--head", head, "--config", empty.path,
        ])
        #expect(without.status == 0, "\(without.stderr)")
        #expect(without.stdout.contains("config (CF-1, CF-3): \(empty.path) (--config); test_support: none; "
            + "snapshots: none"))
        #expect(!without.stdout.contains("support-affected"), "\(without.stdout)")
    }
}
