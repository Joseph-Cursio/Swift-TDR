import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

@Suite("A build gets a short list of TD-Review's environment, never an unlisted variable (NFR-13, E116)")
struct SwiftBuildEnvironmentTests {
    static let shell = [
        "PATH": "/opt/swift/bin:/usr/bin", "HOME": "/Users/sam", "TMPDIR": "/t/", "DEVELOPER_DIR": "/X.app",
        "SSH_AUTH_SOCK": "/s/agent", "PKG_CONFIG_PATH": "/opt/lib/pkgconfig", "LANG": "en_US.UTF-8",
        "HTTPS_PROXY": "http://proxy:8080", "GITHUB_TOKEN": "ghp_x", "AWS_SECRET_ACCESS_KEY": "y",
        "GIT_CONFIG_VALUE_0": "AUTHORIZATION: basic z", "GIT_DIR": "/elsewhere/.git",
    ]

    @Test("Toolchain, path, network and language variables pass; tokens and git's redirections do not")
    func allowlist() {
        let environment = SwiftBuildEnvironment.environment(requested: [], inherited: Self.shell)
        #expect(environment == [
            "PATH": "/opt/swift/bin:/usr/bin", "HOME": "/Users/sam", "TMPDIR": "/t/", "DEVELOPER_DIR": "/X.app",
            "SSH_AUTH_SOCK": "/s/agent", "PKG_CONFIG_PATH": "/opt/lib/pkgconfig", "LANG": "en_US.UTF-8",
            "HTTPS_PROXY": "http://proxy:8080",
        ])
    }

    @Test("A build without PATH gets the system's")
    func path() {
        let environment = SwiftBuildEnvironment.environment(requested: [], inherited: [:])
        #expect(environment == ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"])
    }

    @Test("--pass-env passes the variable it names, and the header names it without its value")
    func requested() {
        let environment = SwiftBuildEnvironment.environment(requested: ["GITHUB_TOKEN"], inherited: Self.shell)
        #expect(environment["GITHUB_TOKEN"] == "ghp_x")
        #expect(environment["AWS_SECRET_ACCESS_KEY"] == nil)
        let lines = SwiftBuildEnvironment.disclosures(requested: ["GITHUB_TOKEN", "CI", "CI"], inherited: Self.shell)
        #expect(lines.count == 1)
        #expect(lines[0].contains("--pass-env passed CI, GITHUB_TOKEN to builds and tests (NFR-13)"))
        #expect(!lines[0].contains("ghp_x"))
    }

    @Test("A proxy with a user name or password is withheld and said to be, unless asked for", arguments: [
        "HTTPS_PROXY", "https_proxy", "ALL_PROXY",
    ])
    func proxy(name: String) {
        let inherited = [name: "http://sam:hunter2@proxy:8080"]
        #expect(SwiftBuildEnvironment.environment(requested: [], inherited: inherited)[name] == nil)
        let lines = SwiftBuildEnvironment.disclosures(requested: [], inherited: inherited)
        #expect(lines.count == 2)
        #expect(lines.last?.hasPrefix("\(name) is set and may hold a password or token") == true)
        #expect(!lines.joined().contains("hunter2"))

        #expect(SwiftBuildEnvironment.environment(requested: [name], inherited: inherited)[name] == inherited[name])
        #expect(SwiftBuildEnvironment.disclosures(requested: [name], inherited: inherited).count == 1)
    }

    @Test("The header's lines use no bill-of-health wording (FI-9)")
    func wording() {
        let lines = SwiftBuildEnvironment.disclosures(requested: ["CI"], inherited: ["HTTP_PROXY": "http://a@b"])
        #expect(lines.count == 2)
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }

    @Test("A login for SwiftPM or git, and an SSH command that types a password, are withheld and named", arguments: [
        ("SWIFTPM_REGISTRY_TOKEN", "t0ken"), ("GIT_CONFIG_COUNT", "1"), ("GIT_SSH_COMMAND", "sshpass -p t0ken ssh"),
    ])
    func credential(name: String, value: String) {
        #expect(SwiftBuildEnvironment.environment(requested: [], inherited: [name: value])[name] == nil)
        #expect(SwiftBuildEnvironment.environment(requested: [name], inherited: [name: value])[name] == value)
        let lines = SwiftBuildEnvironment.disclosures(requested: [], inherited: [name: value])
        #expect(lines.last?.hasPrefix("\(name) is set") == true)
        #expect(!lines.joined().contains("t0ken"))
        let plain = ["GIT_SSH_COMMAND": "ssh -i /keys/deploy"]
        #expect(SwiftBuildEnvironment.environment(requested: [], inherited: plain)["GIT_SSH_COMMAND"] != nil)
    }

    @Test("A test process gets the named variable over the file's, and never in place of TD-Review's own")
    func testProcess() {
        let variables = SwiftBuildEnvironment.testVariables(
            pinned: ["MODE": "file", "KEPT": "file"], requested: ["MODE", "HOME", "TZ"],
            inherited: ["MODE": "shell", "HOME": "/Users/sam", "TZ": "CET", "OTHER": "x"]
        )
        #expect(variables == ["MODE": "shell", "KEPT": "file", "HOME": "/Users/sam", "TZ": "CET"])
        let environment = SwiftDeterminismControls.testEnvironment(home: "/h", temporary: "/t", configured: variables)
        #expect(environment["MODE"] == "shell")
        #expect(environment["HOME"] == "/h")
        #expect(environment["TZ"] == "UTC")
    }

    @Test("A passed value reads <NAME> in the report, also as a URL spells it; a short one stays")
    func redaction() {
        let values = ["TOKEN": "p@ss/word1", "LONGER": "p@ss/word1-more", "FLAG": "1"]
        let redactions = SwiftBuildEnvironment.redactions(requested: ["FLAG", "TOKEN", "LONGER"], inherited: values)
        let scrubber = RunPathScrubber(scratch: "/w/run", machineRoots: MachineRoots(), redactions: redactions)
        #expect(scrubber.scrub("https://p@ss/word1@host p%40ss%2Fword1 p@ss/word1-more 1")
            == "https://<TOKEN>@host <TOKEN> <LONGER> 1")
        // Before the bound (NO-2): the paths a log is read with blank it too.
        #expect(PackagePaths(root: "/w/run/r00", run: scrubber).scrub("p@ss/word1") == "<TOKEN>")
    }

    @Test("A failed build's warning names the arms and the option; none without a failure")
    func hint() throws {
        #expect(SwiftBuildEnvironment.failureHint(arms: []) == nil)
        let hint = try #require(SwiftBuildEnvironment.failureHint(arms: ["R11"]))
        #expect(hint.hasPrefix("R11 did not build"))
        #expect(hint.contains("--pass-env NAME"))
        #expect(DenyList.violations(in: hint).isEmpty)
    }

    @Test("A manifest that stops itself says why in the diagnostic")
    func manifestCause() {
        let log = """
            error: 'workspace': Invalid manifest (compiled with: ["/usr/bin/swiftc", "-L"])
            main/Package.swift:3: Fatal error: Please set JDK_ROOT
            """
        let reading = SwiftBuildLogParser.read(log, paths: PackagePaths(root: "/w"))
        #expect(reading.unlocated == ["'workspace': Invalid manifest: Fatal error: Please set JDK_ROOT"])

        // The compiler's warning about the code after `fatalError` stands between, its last line unfinished.
        let warning = "/w/Package.swift:4:5: warning: will never be executed\n4 | let |main/"
        let warned = log.replacing("main/", with: warning)
        let cause = SwiftBuildLogParser.read(warned, paths: PackagePaths(root: "/w")).unlocated
        #expect(cause == ["'workspace': Invalid manifest: Fatal error: Please set JDK_ROOT"])

        let stops = [
            "Precondition failed: Set X", "Assertion failed: Set X", "Fatal error: Error raised at top level: X",
        ]
        for stop in stops {
            let stopped = log.replacing("Fatal error: Please set JDK_ROOT", with: stop)
            let reason = SwiftBuildLogParser.read(stopped, paths: PackagePaths(root: "/w")).unlocated
            #expect(reason == ["'workspace': Invalid manifest: \(stop)"])
        }

        // Another error's text is not this manifest's.
        let other = log.replacing("main/", with: "error: other\nmain/")
        #expect(SwiftBuildLogParser.read(other, paths: PackagePaths(root: "/w")).unlocated.first
            == "'workspace': Invalid manifest")
    }

    @Test("A passed value is blanked in every spelling an encoder or a string literal gives it", arguments: [
        "dash-SECRET/1", "dash-SECRET%2F1", "dash-SECRET%2f1", "dash%2DSECRET%2F1", "dash-SECRET\\/1",
    ])
    func spellings(text: String) {
        let redactions = SwiftBuildEnvironment.redactions(requested: ["TOKEN"], inherited: ["TOKEN": "dash-SECRET/1\n"])
        let scrubber = RunPathScrubber(scratch: "/w/run", machineRoots: MachineRoots(), redactions: redactions)
        #expect(scrubber.scrub("a://\(text)@b") == "a://<TOKEN>@b")
        #expect(scrubber.scrub("dash-SECRET.1") == "dash-SECRET.1")
    }

    @Test("A value of many lines is blanked whole, line by line, and as one escaped line")
    func lines() {
        let key = "-----BEGIN KEY-----\nMIIEvQIBADAN\n-----END KEY-----"
        let redactions = SwiftBuildEnvironment.redactions(requested: ["KEY"], inherited: ["KEY": key + "\n"])
        let scrubber = RunPathScrubber(scratch: "/w/run", machineRoots: MachineRoots(), redactions: redactions)
        #expect(scrubber.scrub("(\(key))") == "(<KEY>)")
        #expect(scrubber.scrub("(" + key.replacing("\n", with: "\\n") + ")") == "(<KEY>)")
        // XCTest's console: the first line is the message, each other line a detail.
        let issue = IssueEvidence(location: nil, message: "(\"-----BEGIN KEY-----", details: ["MIIEvQIBADAN", "x"])
        let scrubbed = scrubber.scrub(issue)
        #expect(scrubbed.message == "(\"<KEY>")
        #expect(scrubbed.details == ["<KEY>", "x"])
    }

    @Test("A passed value above the scratch directory leaves no random name in the report (NFR-1)")
    func parentOfScratch() {
        let redactions = SwiftBuildEnvironment.redactions(
            requested: ["RUNNER_TEMP"], inherited: ["RUNNER_TEMP": "/var/runner/T"]
        )
        let scrubber = RunPathScrubber(
            scratch: "/var/runner/T/td-review-arms/ABC", machineRoots: MachineRoots(), redactions: redactions
        )
        #expect(scrubber.scrub("/private/var/runner/T/td-review-arms/ABC/r00/a /var/runner/T/b")
            == "<run>/r00/a <RUNNER_TEMP>/b")
    }

    @Test("X3 reads a diagnostic's symbol also where a passed value is its name")
    func restored() {
        let redactions = SwiftBuildEnvironment.redactions(requested: ["PROJ"], inherited: ["PROJ": "LegacyTotal"])
        let scrubber = RunPathScrubber(scratch: "/w/run", machineRoots: MachineRoots(), redactions: redactions)
        let issue = IssueEvidence(location: nil, message: "cannot find 'LegacyTotal' in scope")
        let scrubbed = scrubber.scrub(issue)
        #expect(scrubbed.message == "cannot find '<PROJ>' in scope")
        #expect(scrubber.restored(scrubbed) == issue)
    }

    @Test("The controls and the fingerprint say a passed variable replaced the file's, without its value")
    func described() throws {
        let variables = SwiftBuildEnvironment.describedVariables(
            pinned: ["MODE": "file", "KEPT": "file"], requested: ["MODE", "EXTRA"]
        )
        #expect(variables == ["MODE": "<MODE>", "KEPT": "file", "EXTRA": "<EXTRA>"])
        let control = try #require(SwiftDeterminismControls.controls(configured: variables).last)
        #expect(control.setting == "EXTRA=<EXTRA>, KEPT=file, MODE=<MODE>")
        let lines = SwiftBuildEnvironment.disclosures(
            requested: ["MODE", "EXTRA"], pinned: ["MODE": "file"], inherited: [:]
        )
        #expect(lines[0].contains("passed EXTRA, MODE to builds and tests, over the configuration's `pinned` for MODE"))
    }

    @Test("GIT_CONFIG_COUNT brings the keys and values it counts, without which git stops")
    func gitConfiguration() {
        let counted = [
            "GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "a.b", "GIT_CONFIG_VALUE_0": "t", "GIT_CONFIG_KEY_1": "stale",
        ]
        #expect(SwiftBuildEnvironment.completed(["GIT_CONFIG_COUNT"], inherited: counted)
            == ["GIT_CONFIG_COUNT", "GIT_CONFIG_KEY_0", "GIT_CONFIG_VALUE_0"])
        #expect(SwiftBuildEnvironment.completed(["CI"], inherited: counted) == ["CI"])
    }

    @Test("A variable TD-Review sets itself is refused, as tests would not get it", arguments: ["TZ", "HOME", "PATH"])
    func reserved(name: String) {
        let problem = SwiftBuildEnvironment.problem(with: [name], inherited: [name: "x"])
        let start = "--pass-env cannot pass \(name): TD-Review sets what every test process gets"
        #expect(problem?.hasPrefix(start) == true)
    }

    @Test("Scrubbing twice changes nothing more, also where a placeholder's name holds another value")
    func twice() {
        let values = ["DEMO_LegacyTotal": "LegacyTotal", "TOKEN_VAR": "GITHUB_TOKEN", "GITHUB_TOKEN": "ghp_secret1"]
        let redactions = SwiftBuildEnvironment.redactions(requested: Array(values.keys), inherited: values)
        let scrubber = RunPathScrubber(scratch: "/w/run", machineRoots: MachineRoots(), redactions: redactions)
        let once = scrubber.scrub("LegacyTotal ghp_secret1 GITHUB_TOKEN")
        #expect(once == "<DEMO_LegacyTotal> <GITHUB_TOKEN> <TOKEN_VAR>")
        #expect(scrubber.scrub(once) == once)
    }

    @Test("A key file of 50 lines is blanked from thousands of messages without a compilation for each")
    func manyMessages() {
        let key = (0..<50).map { "line-\($0)-of-the-key-file" }.joined(separator: "\n")
        let redactions = SwiftBuildEnvironment.redactions(requested: ["KEY"], inherited: ["KEY": key])
        let scrubber = RunPathScrubber(scratch: "/w/run", machineRoots: MachineRoots(), redactions: redactions)
        let elapsed = ContinuousClock().measure {
            for index in 0..<2_000 {
                #expect(scrubber.redact("\(index): line-7-of-the-key-file") == "\(index): <KEY>")
            }
        }
        #expect(elapsed < .seconds(10))
    }

    @Test("A tab in a value is blanked as itself and as a string literal writes it")
    func tab() {
        let redactions = SwiftBuildEnvironment.redactions(requested: ["PAIR"], inherited: ["PAIR": "user\tp4ssw0rd"])
        #expect(Redactor(redactions).redact("user\tp4ssw0rd user\\tp4ssw0rd") == "<PAIR> <PAIR>")
    }
}
