import Foundation
import RevidCore

/// E109, §12.6's fresh-home row: the fresh home's own keychain.
///
/// On macOS a test process whose `HOME` is a new, empty directory has no default keychain, and a
/// file-based Keychain call with user interaction allowed then blocks (presumably on a "keychain not found"
/// prompt nobody can answer) until the watchdog stops it (splint #32 in the NFR-15 study: three
/// `CredentialTests` read TIMEOUT). Before each test process revid creates an empty keychain with an
/// empty password in that home, unlocked and with no lock timeout, and makes it the home's default and
/// only user search-list entry. A test's items land there and go with the arm's workspace, and the
/// developer's own keychains are not on the search list. Elsewhere it does nothing.
enum TestKeychain {
    static let fileName = "revid-test.keychain-db"
    /// Seconds a `security` command may go without output before the supervisor stops it.
    static let inactivityTimeout = 30.0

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

    /// The arm's warning when the setup failed: `cause` says how (FI-9's deny list holds for it).
    static func warning(_ cause: String) -> String {
        "the test keychain could not be set up (E109): \(cause); a Keychain call with user interaction allowed "
            + "may wait until the watchdog"
    }

    /// How a `security` command that did not succeed ended, as the locale probe words it (E102).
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
    /// `home`), each command's output in `logDirectory`. Returns `nil`, or a warning naming the first
    /// command that failed or the preferences file that is missing after them; the tests run either way.
    static func prepare(home: String, environment: [String: String], logDirectory: String) -> String? {
        #if os(macOS)
        for directory in [FilePath.parent(path(home: home)), FilePath.parent(preferences(home: home))] {
            try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        }
        for (index, arguments) in commands(home: home).enumerated() {
            let request = ProcessRequest(
                executable: "/usr/bin/security",
                arguments: arguments,
                environment: environment,
                directory: home,
                logPath: FilePath.join(logDirectory, "keychain-\(index + 1).txt"),
                inactivityTimeout: inactivityTimeout
            )
            let outcome = try? SupervisedProcess.run(request)
            guard let outcome, outcome.termination.succeeded, !outcome.timedOut else {
                return warning("`security \(arguments[0])` \(describe(outcome))")
            }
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
