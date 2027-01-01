import Foundation
import TDReviewCore

/// E109, §12.6's fresh-home row: the fresh home's own keychain.
///
/// On macOS a test process whose `HOME` is a new, empty directory has no default keychain, and a
/// file-based Keychain call with user interaction allowed then blocks (presumably on a "keychain not found"
/// prompt nobody can answer) until the watchdog stops it (splint #32 in the NFR-15 study: three
/// `CredentialTests` read TIMEOUT). Before each test process TD-Review creates an empty keychain with an
/// empty password in that home, unlocked and with no lock timeout, and makes it the home's default and
/// only user search-list entry. A test's items land there and go with the arm's workspace, and the
/// developer's own keychains are not on the search list. Elsewhere it does nothing.
///
/// The commands run in one supervised shell: each supervised process costs about 0.7 s of polling and
/// process listings, and every test process pays for this setup (#29).
enum TestKeychain {
    static let fileName = "td-review-test.keychain-db"
    static let logName = "keychain.txt"
    /// Seconds one `security` command may take before the supervisor stops it: the script's line before each
    /// command is output, so every command gets the whole time.
    static let inactivityTimeout = 30.0
    /// Starts the line the script writes before each command; the command's name follows.
    static let stepMarker = "td-review-step: "

    /// The keychain's path in `home`.
    static func path(home: String) -> String {
        FilePath.join(FilePath.join(home, "Library/Keychains"), fileName)
    }

    /// The `security` commands that set it up, in order.
    static func commands(home: String) -> [[String]] {
        let keychain = path(home: home)
        return [
            ["create-keychain", "-p", "", keychain],
            // Neither -t nor -l: no lock after a timeout or on sleep, so a long run cannot meet a locked
            // keychain and its unlock prompt.
            ["set-keychain-settings", keychain],
            ["unlock-keychain", "-p", "", keychain],
            ["list-keychains", "-d", "user", "-s", keychain],
            ["default-keychain", "-d", "user", "-s", keychain],
        ]
    }

    /// The `/bin/sh` script that runs ``commands(home:)`` in order and stops at the first that fails, with its
    /// status.
    static func script(home: String) -> String {
        let steps = commands(home: home).map { arguments in
            let words = arguments.map(shellWord).joined(separator: " ")
            return "echo '\(stepMarker)\(arguments[0])'\n/usr/bin/security \(words) || exit $?\n"
        }
        return steps.joined()
    }

    /// `text` as one literal word of a shell command.
    static func shellWord(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// The last command the script started, from its `log`, as a warning names it.
    static func lastStep(log: String) -> String {
        let lines = log.split(whereSeparator: \.isNewline)
        let step = lines.last { $0.hasPrefix(stepMarker) }
        return step.map { "`security \($0.dropFirst(stepMarker.count))`" } ?? "the shell that runs `security`"
    }

    /// The arm's warning when the setup failed: `cause` says how (FI-9's deny list holds for it).
    static func warning(_ cause: String) -> String {
        "the test keychain could not be set up (E109): \(cause); a Keychain call with user interaction allowed "
            + "may wait until the watchdog"
    }

    /// How a setup that did not succeed ended, as the locale probe words it (E102). The shell reports a
    /// command that a signal ended as status 128 plus the signal.
    static func describe(_ outcome: ProcessOutcome?) -> String {
        guard let outcome else {
            return "could not be started"
        }
        if outcome.timedOut {
            return "showed no progress for \(Int(inactivityTimeout)) s and was stopped"
        }
        switch outcome.termination {
        case .exited(let status):
            return "exited with status \(status)"

        case .signalled(let signal):
            return "was stopped by signal \(signal)"
        }
    }

    /// The home's preferences file that `list-keychains` and `default-keychain` write. Without its
    /// directory they exit 0 and record nothing (measured on macOS 27.0), so the home has no default.
    static func preferences(home: String) -> String {
        FilePath.join(FilePath.join(home, "Library/Preferences"), "com.apple.security.plist")
    }

    /// Sets the keychain up in `home` with the test process's own `environment` (whose `HOME` is
    /// `home`), the commands' output in `logDirectory`. Returns `nil`, or a warning naming the command
    /// that failed or the preferences file that is missing after them; the tests run either way.
    static func prepare(home: String, environment: [String: String], logDirectory: String) -> String? {
        #if os(macOS)
        for directory in [FilePath.parent(path(home: home)), FilePath.parent(preferences(home: home))] {
            try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        }
        let log = FilePath.join(logDirectory, logName)
        let request = ProcessRequest(
            executable: "/bin/sh",
            arguments: ["-c", script(home: home)],
            environment: environment,
            directory: home,
            logPath: log,
            inactivityTimeout: inactivityTimeout
        )
        let outcome = try? SupervisedProcess.run(request)
        guard let outcome, outcome.termination.succeeded, !outcome.timedOut else {
            let output = outcome.flatMap { _ in FileManager.default.contents(atPath: log) } ?? Data()
            return warning("\(lastStep(log: String(bytes: output, encoding: .utf8) ?? "")) \(describe(outcome))")
        }
        guard FileManager.default.fileExists(atPath: preferences(home: home)) else {
            return warning("`security` wrote no preferences file in the fresh home")
        }
        return nil
        #else
        return nil
        #endif
    }
}
