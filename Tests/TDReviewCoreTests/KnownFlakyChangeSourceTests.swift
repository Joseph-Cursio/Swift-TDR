import Foundation
@testable import TDReviewCore
import Testing

/// E128: whose change to the known-flaky list it is, in real repositories, and the commands that name the tests.
@Suite("CF-2: the pull request's own change to the known-flaky list")
struct KnownFlakyChangeSourceTests {
    private static let changes = "the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the "
        + "change applies once it is merged, or now with --config"

    /// The base has `fork`; the pull request makes it `head` (`nil`: leaves it), and main has since made it `main`.
    private static func load(fork: String?, head: String?, main: String?) throws -> ConfigLoader.Loaded {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let start = try ConfigLoaderTests.basePackage(fixture, config: fork)
        let mainName = try fixture.git("rev-parse", "--abbrev-ref", "HEAD")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        try fixture.git("checkout", "-q", "-b", "feature")
        try fixture.write("Sources/Lib/New.swift", "public func two() -> Int { 2 }\n")
        if let head {
            try fixture.write(".td-review.yml", head)
        }
        let tip = try fixture.commit("feature")
        var base = start
        if let main {
            try fixture.git("checkout", "-q", mainName)
            try fixture.write(".td-review.yml", main)
            base = try fixture.commit("main")
        }
        return try ConfigLoader.load(
            repository: fixture.repository, base: base, head: tip, packagePrefix: "", explicitPath: nil
        )
    }

    @Test("Main's own change to the list, or its correction of the file, isn't the pull request's")
    func onlyMain() throws {
        for fork in ["known_flaky: [a, b]\n", "tier: 9\n", "bogus: 1\n"] {
            let loaded = try Self.load(fork: fork, head: nil, main: "known_flaky: [a, m]\n")
            #expect(loaded.knownFlakyChange.isEmpty, "\(fork)")
            #expect(loaded.warnings == [Self.changes], "\(fork)")
        }
    }

    @Test("Both change the list: only what the pull request does is named")
    func both() throws {
        let loaded = try Self.load(
            fork: "known_flaky: [a, b]\n", head: "known_flaky: [b, p]\n", main: "known_flaky: [a, b, m]\n"
        )
        #expect(loaded.knownFlakyChange.added == ["p"])
        #expect(loaded.knownFlakyChange.removed == ["a"])
    }

    @Test("A list the pull request started from that can't be read: the warning says what is compared")
    func unreadableFork() throws {
        let loaded = try Self.load(
            fork: "known_flaky: [a]\nbogus: 1\n", head: "known_flaky: [a]\n", main: "known_flaky: [a, m]\n"
        )
        #expect(loaded.knownFlakyChange.removed == ["m"])
        #expect(loaded.warnings.count == 2)
        #expect(loaded.warnings.last?.hasSuffix("a difference may be the base's change, not the PR's") == true)
    }

    @Test("No common commit, as in a shallow clone: the same")
    func noCommonCommit() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try ConfigLoaderTests.basePackage(fixture, config: nil)
        try fixture.git("checkout", "-q", "--orphan", "other")
        try fixture.write(".td-review.yml", "known_flaky: [p]\n")
        let head = try fixture.commit("other")
        let loaded = try ConfigLoader.load(
            repository: fixture.repository, base: base, head: head, packagePrefix: "", explicitPath: nil
        )
        #expect(loaded.knownFlakyChange.added == ["p"])
        #expect(loaded.warnings.last?.contains("can't tell which known-flaky list the PR started from") == true)
    }

    /// Each took the parser from ten seconds to minutes, or never ended.
    private static let slowFiles: [String: String] = {
        let levels = (1..<40).map { "a\($0): &a\($0) [*a\($0 - 1),*a\($0 - 1)]" }.joined(separator: "\n")
        let nested = String(repeating: "{? ", count: 500) + "[" + String(repeating: "x,", count: 3_000) + "x]"
            + String(repeating: " : 1}", count: 500)
        return [
            "may use a YAML anchor (`&name`)": "a0: &a0 [x,x]\n\(levels)\n? *a39\n: 1\n",
            "has more than 100 of `[`, `{` and `? `": "b: \(nested)\n" + String(repeating: "a: 1\n", count: 150),
            "is larger than 64 KiB": String(repeating: "tier: 1\n", count: 9_000),
        ]
    }()

    @Test("A file that could take the parser minutes is left unread", arguments: slowFiles.keys.sorted())
    func limits(_ reason: String) throws {
        let loaded = try Self.load(fork: nil, head: Self.slowFiles[reason], main: nil)
        #expect(loaded.warnings.last
            == "TD-Review doesn't say which tests the PR lists as known flaky: .td-review.yml at head \(reason)")
        #expect(loaded.knownFlakyChange.isEmpty)
    }

    @Test("A file within the limits is read in seconds, however often it repeats a key", .timeLimit(.minutes(1)))
    func repeats() throws {
        for text in [String(repeating: "a: 1\n", count: 13_100), "{" + String(repeating: "a,", count: 32_000) + "}"] {
            let loaded = try Self.load(fork: nil, head: text, main: nil)
            #expect(loaded.warnings.last?.contains("`a` is set twice") == true)
        }
    }

    @Test("What an ordinary file holds isn't refused: globs, stars and `&` in comments, brackets in some names")
    func ordinary() {
        let globs = (0..<40).map { "  - \"**/S\($0)*/*.json\"\n  - \"Tests/Foo-*/\($0)?.png\"\n" }.joined()
        let comments = (0..<40).map { "# * item \($0), R&D & more\n#*** part ***\n" }.joined()
        let names = "known_flaky: [" + (0..<40).map { "\"T/a\($0)[x]()\"" }.joined(separator: ", ") + "]\n"
        #expect(PullRequestConfig.refusal(Data((comments + "snapshots:\n" + globs + names).utf8)) == nil)
    }

    @Test("An anchor, or a nested key, is found wherever YAML allows one")
    func bounds() {
        for text in ["&a x", "[&a x", "{b: &a x", ",&_a x", "\t&-a x", "\u{2028}&a x", "\"k\":&a x"] {
            #expect(PullRequestConfig.refusal(Data(text.utf8)) != nil, "\(text)")
        }
        for opener in ["[", "{", "? ", "?\t", "?\n", "?\r", "?\u{85}", "?\u{2028}"] {
            let refused = [100, 101].map { count in
                PullRequestConfig.refusal(Data(String(repeating: opener, count: count).utf8)) != nil
            }
            #expect(refused == [false, true], "\(opener.debugDescription)")
        }
    }

    @Test("A mistake that the base has corrected since: nothing is said of the merged file")
    func correctedMistake() throws {
        let fork = "known_flaky: [a]\nbogus: 1\n"
        let head = "known_flaky: [a, p]\nbogus: 1\n"
        let corrected = try #require(try Self.load(fork: fork, head: head, main: "known_flaky: [a]\n").warnings.last)
        #expect(corrected.contains("so it can't say which tests the PR lists as known flaky: .td-review.yml at head"))
        #expect(!corrected.contains("once it is merged"))
        let own = try #require(try Self.load(fork: "tier: 1\n", head: head, main: nil).warnings.last)
        #expect(own.contains("once it is merged as it is, TD-Review stops at this file"))
    }

    /// A branch and main that were each merged into the other, so there are two best common ancestors, whose lists are
    /// `p` and `m`. Both then list both, `head` changes the branch's list and `main` the base's.
    private static func crossed(head: String?, main: String?) throws -> ConfigLoader.Loaded {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        _ = try ConfigLoaderTests.basePackage(fixture, config: nil)
        func commit(_ list: String, on branch: String) throws -> String {
            try fixture.git("checkout", "-q", branch)
            try fixture.write(".td-review.yml", "known_flaky: [\(list)]\n")
            return try fixture.commit("\(branch) lists \(list)")
        }
        func merge(_ other: String, into branch: String) throws {
            try fixture.git("checkout", "-q", branch)
            try fixture.git("merge", "-q", "--no-commit", "-s", "ours", other)
            try fixture.write(".td-review.yml", "known_flaky: [m, p]\n")
            _ = try fixture.commit("merge into \(branch)")
        }
        try fixture.git("branch", "feature")
        try fixture.git("branch", "trunk")
        let feature = try commit("p", on: "feature")
        let trunk = try commit("m", on: "trunk")
        try merge(trunk, into: "feature")
        try merge(feature, into: "trunk")
        if let head { _ = try commit(head, on: "feature") }
        if let main { _ = try commit(main, on: "trunk") }
        #expect(try fixture.repository.mergeBases("trunk", "feature").sorted() == [feature, trunk].sorted())
        return try ConfigLoader.load(
            repository: fixture.repository, base: fixture.repository.resolveCommit("trunk"),
            head: fixture.repository.resolveCommit("feature"), packagePrefix: "", explicitPath: nil
        )
    }

    @Test("Two commits it may have started from, with different lists: the warning says what is compared")
    func crossedBranches() throws {
        let removed = try Self.crossed(head: "m", main: nil)
        #expect(removed.knownFlakyChange.removed == ["p"])
        #expect(removed.warnings.last?.contains("can't tell which known-flaky list the PR started from") == true)
        let onlyMain = try Self.crossed(head: nil, main: "m")
        #expect(onlyMain.warnings.last?.hasSuffix("a difference may be the base's change, not the PR's") == true)
    }

    @Test("A mistake is quoted, and cut when it is long")
    func longMistake() throws {
        let loaded = try Self.load(fork: nil, head: String(repeating: "k", count: 50_000) + ": 1\n", main: nil)
        let warning = try #require(loaded.warnings.last)
        let stop = "once it is merged as it is, TD-Review stops at this file: \".td-review.yml at head: "
        #expect(warning.contains(stop))
        #expect(warning.count < 600)
        let bell = try Self.load(fork: nil, head: "\"b\\ad\": 1\n", main: nil)
        #expect(bell.warnings.last?.contains("\\a") == true)
        #expect(bell.warnings.last?.contains("\u{7}") == false)
    }

    @Test("td-review config and td-review classify name the tests; the terminal names ten, classify's JSON all")
    func commands() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try ConfigLoaderTests.basePackage(fixture, config: "known_flaky: [OtherTests/stillOne()]\n")
        let invented = (10..<22).map { "AAA/t\($0)()" }.joined(separator: ", ")
        try fixture.write(".td-review.yml", "known_flaky: [\(invented), LibTests/isOne()]\n")
        try fixture.delete("Tests/OtherTests/O.swift")
        let head = try fixture.commit("lists")
        let arguments = ["--package-path", fixture.root.path, "--base", base, "--head", head]
        let config = try CLIRun.tdReview(["config"] + arguments).stderr
        #expect(config.contains("the PR puts 13 tests on the known-flaky list"))
        #expect(config.contains("AAA/t19() +3 more\n"))
        #expect(config.contains("the PR takes 1 test off the known-flaky list"))
        let text = try CLIRun.tdReview(["classify"] + arguments).stdout
        #expect(text.contains("(CF-2): LibTests/isOne(), AAA/t10() (TD-Review finds no such test), "))
        #expect(text.contains(" +3 more (listed in --format json)\n"))
        #expect(text.contains("(CF-2): OtherTests/stillOne() (deleted by the PR)\n"))
        let json = try CLIRun.tdReview(["classify", "--format", "json"] + arguments).stdout
        #expect(json.contains("t21()") && !json.contains("more (listed in"))
    }

    @Test("td-review classify knows a renamed test by both names")
    func classifyRenamed() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try ConfigLoaderTests.basePackage(fixture, config: "known_flaky: [LibTests/isOne()]\n")
        let path = fixture.root.appendingPathComponent("Tests/LibTests/T.swift")
        let source = try String(contentsOf: path, encoding: .utf8)
        try fixture.write("Tests/LibTests/T.swift", source.replacingOccurrences(of: "isOne", with: "isStillOne"))
        try fixture.write(".td-review.yml", "known_flaky: [LibTests/isStillOne()]\n")
        let moved = try fixture.commit("rename both")
        try fixture.write(".td-review.yml", "known_flaky: []\n")
        let off = try fixture.commit("take it off")
        func classify(_ head: String) throws -> String {
            try CLIRun.tdReview(
                ["classify", "--package-path", fixture.root.path, "--base", base, "--head", head]
            )
            .stdout
        }
        #expect(try !classify(moved).contains("known-flaky list, so"))
        #expect(try classify(off).contains("again (CF-2): LibTests/isOne()\n"))
    }

    @Test("td-review classify quotes a name or a mistake once, as td-review config does")
    func quotedOnce() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try ConfigLoaderTests.basePackage(fixture, config: nil)
        func warning(_ command: String, _ config: String) throws -> String {
            try fixture.write(".td-review.yml", config)
            let head = try fixture.commit("config")
            let run = try CLIRun.tdReview(
                [command, "--package-path", fixture.root.path, "--base", base, "--head", head]
            )
            let lines = (run.stdout + run.stderr).split(separator: "\n").filter { $0.hasPrefix("warning: ") }
            return String(try #require(lines.first { $0.contains("known flaky") || $0.contains("known-flaky") }))
        }
        let names = try warning("classify", #"known_flaky: ["T/`adds one, always`()", "bad\nname"]"#)
        #expect(names.hasSuffix(#"(CF-2): "T/`adds one, always`()" (TD-Review finds no such test), "bad\nname" "#
            + "(TD-Review finds no such test)"))
        #expect(names.hasPrefix("warning: the PR puts 2 tests"))
        let mistake = #""b\"ad": 1"#
        let classified = try warning("classify", mistake)
        #expect(try classified == warning("config", mistake + "\n"))
        #expect(classified.hasPrefix("warning: TD-Review can't use the PR's .td-review.yml"))
    }
}
