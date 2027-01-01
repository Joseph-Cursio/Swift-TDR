import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E109: each test process's fresh home gets its own empty, unlocked default keychain on macOS.
@Suite("E109: the fresh home's own keychain")
struct TestKeychainTests {
    @Test("The commands create the home's keychain, never lock it, unlock it, and make it the default and only entry")
    func commands() {
        let keychain = "/h/Library/Keychains/td-review-test.keychain-db"
        #expect(TestKeychain.path(home: "/h") == keychain)
        #expect(TestKeychain.commands(home: "/h") == [
            ["create-keychain", "-p", "", keychain],
            ["set-keychain-settings", keychain],
            ["unlock-keychain", "-p", "", keychain],
            ["list-keychains", "-d", "user", "-s", keychain],
            ["default-keychain", "-d", "user", "-s", keychain],
        ])
    }

    @Test("One script runs the commands in order, names each before it, and stops at the first that fails")
    func script() {
        let keychain = "'/h/Library/Keychains/td-review-test.keychain-db'"
        #expect(TestKeychain.script(home: "/h") == """
        echo 'td-review-step: create-keychain'
        /usr/bin/security 'create-keychain' '-p' '' \(keychain) || exit $?
        echo 'td-review-step: set-keychain-settings'
        /usr/bin/security 'set-keychain-settings' \(keychain) || exit $?
        echo 'td-review-step: unlock-keychain'
        /usr/bin/security 'unlock-keychain' '-p' '' \(keychain) || exit $?
        echo 'td-review-step: list-keychains'
        /usr/bin/security 'list-keychains' '-d' 'user' '-s' \(keychain) || exit $?
        echo 'td-review-step: default-keychain'
        /usr/bin/security 'default-keychain' '-d' 'user' '-s' \(keychain) || exit $?

        """)
        #expect(TestKeychain.shellWord("it's $HOME") == "'it'\\''s $HOME'")
    }

    @Test("The log's last step line names the command a warning is about")
    func lastStep() {
        let log = "td-review-step: create-keychain\ntd-review-step: unlock-keychain\nsecurity: SecKeychainUnlock: no\n"
        #expect(TestKeychain.lastStep(log: log) == "`security unlock-keychain`")
        #expect(TestKeychain.lastStep(log: "") == "the shell that runs `security`")
    }

    @Test("A failed setup's warning names the command and how it ended, in FI-9's words")
    func warning() {
        let started = TestKeychain.describe(nil)
        let exited = TestKeychain.describe(ProcessOutcome(termination: .exited(1), timedOut: false, logPath: "l"))
        let signalled = TestKeychain.describe(ProcessOutcome(termination: .signalled(9), timedOut: false, logPath: "l"))
        let stalled = TestKeychain.describe(ProcessOutcome(termination: .signalled(9), timedOut: true, logPath: "l"))
        #expect(started == "could not be started")
        #expect(exited == "exited with status 1")
        #expect(signalled == "was stopped by signal 9")
        #expect(stalled == "showed no progress for 30 s and was stopped")
        let texts = [started, exited, signalled, stalled]
            .map { TestKeychain.warning("`security create-keychain` \($0)") }
            + [TestKeychain.warning("`security` wrote no preferences file in the fresh home")]
            + [TestKeychain.warning("\(TestKeychain.lastStep(log: "")) \(started)")]
        #expect(texts[1] == "the test keychain could not be set up (E109): `security create-keychain` exited with "
            + "status 1; a Keychain call with user interaction allowed may wait until the watchdog")
        #expect(texts.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }

    #if os(macOS)
    @Test("Set up in a fresh home, it is the home's default and only keychain and takes new items; the account's stay")
    func setUp() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-kc-\(UUID().uuidString)")
        let home = directory.appendingPathComponent("home").path
        let temporary = directory.appendingPathComponent("tmp").path
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = SwiftDeterminismControls.testEnvironment(home: home, temporary: temporary)
        let account = ProcessInfo.processInfo.environment
        let accountBefore = try security(["default-keychain", "-d", "user"], account, directory, "before")
            + security(["list-keychains", "-d", "user"], account, directory, "before-list")

        #expect(TestKeychain.prepare(home: home, environment: environment, logDirectory: directory.path) == nil)

        let keychain = TestKeychain.path(home: home)
        #expect(FileManager.default.fileExists(atPath: keychain))
        #expect(FileManager.default.fileExists(atPath: TestKeychain.preferences(home: home)))
        let redirected = try security(["default-keychain", "-d", "user"], environment, directory, "default")
        try #require(redirected.contains(keychain))
        let list = try security(["list-keychains", "-d", "user"], environment, directory, "list")
        let entries = list.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        // The temporary directory's /var comes back as /private/var (realpath; Foundation's
        // resolvingSymlinksInPath drops /private again).
        let resolved = realpath(keychain, nil).map { pointer in
            defer { free(pointer) }
            return String(cString: pointer)
        }
        let spellings = [keychain, resolved ?? keychain]
        #expect(spellings.contains { entries == ["\"\($0)\""] }, "list-keychains -d user printed: \(list)")
        // An item written with no keychain named lands in the home's default, here the new keychain.
        let service = "td-review-e109-\(UUID().uuidString)"
        _ = try security(["add-generic-password", "-s", service, "-a", "a", "-w", "w"], environment, directory, "add")
        #expect(try security(["find-generic-password", "-s", service, keychain], environment, directory, "find")
            .contains(service))

        let accountAfter = try security(["default-keychain", "-d", "user"], account, directory, "after")
            + security(["list-keychains", "-d", "user"], account, directory, "after-list")
        #expect(accountAfter == accountBefore)
    }

    @Test("A command that fails stops the setup, and the warning names it and its status; quotes in the path hold")
    func failedSetUp() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-kc 'q' $HOME \(UUID().uuidString)")
        let home = directory.appendingPathComponent("home").path
        let temporary = directory.appendingPathComponent("tmp").path
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = SwiftDeterminismControls.testEnvironment(home: home, temporary: temporary)
        #expect(TestKeychain.prepare(home: home, environment: environment, logDirectory: directory.path) == nil)
        #expect(FileManager.default.fileExists(atPath: TestKeychain.path(home: home)))

        // The keychain is already there, so the first command fails and no later one runs.
        let again = TestKeychain.prepare(home: home, environment: environment, logDirectory: directory.path)
        #expect(again == TestKeychain.warning("`security create-keychain` exited with status 48"))
        let log = directory.appendingPathComponent(TestKeychain.logName)
        let steps = try String(contentsOf: log, encoding: .utf8).split(separator: "\n")
            .filter { $0.hasPrefix(TestKeychain.stepMarker) }
        #expect(steps == ["td-review-step: create-keychain"])

        let unstarted = TestKeychain.prepare(
            home: home, environment: environment, logDirectory: directory.appendingPathComponent("none").path
        )
        #expect(unstarted == TestKeychain.warning("the shell that runs `security` could not be started"))
    }

    /// Runs `security` and returns its output.
    private func security(
        _ arguments: [String], _ environment: [String: String], _ directory: URL, _ name: String
    ) throws -> String {
        let log = directory.appendingPathComponent("\(name).txt").path
        let request = ProcessRequest(
            executable: "/usr/bin/security", arguments: arguments, environment: environment,
            directory: directory.path, logPath: log, inactivityTimeout: 30
        )
        let outcome = try SupervisedProcess.run(request)
        #expect(outcome.termination.succeeded, "security \(arguments[0]): \(outcome.termination)")
        return (try? String(contentsOfFile: log, encoding: .utf8)) ?? ""
    }
    #endif
}
