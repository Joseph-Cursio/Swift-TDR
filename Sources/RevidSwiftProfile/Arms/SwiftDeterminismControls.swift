import Foundation
import RevidCore

/// EX-11, §12.6: the controls pinned in every test process, and the environment it gets.
public enum SwiftDeterminismControls {
    /// Variables pinned in every arm and rerun.
    public static let pinned: [String: String] = [
        "SWIFT_DETERMINISTIC_HASHING": "1",
        "TZ": "UTC",
        "LC_ALL": "en_US_POSIX",
    ]

    /// Variables passed through from revid's own environment: what finds the toolchain, and
    /// nothing else, so no credential reaches a test (NFR-8's spirit in local mode).
    static let passedThrough = ["PATH", "DEVELOPER_DIR", "TOOLCHAINS", "SDKROOT", "USER", "LOGNAME"]

    /// The controls with what each can mask, for the header (EX-11).
    public static let controls: [DeterminismControl] = [
        DeterminismControl(
            name: "deterministic hashing",
            setting: "SWIFT_DETERMINISTIC_HASHING=1",
            mayMask: "real Set and Dictionary order dependence"
        ),
        DeterminismControl(
            name: "time zone and locale",
            setting: "TZ=UTC, LC_ALL=en_US_POSIX",
            mayMask: "locale and time-zone bugs; Foundation's Locale.current may not follow LC_ALL on macOS, "
                + "and AppleLocale is not pinned"
        ),
        DeterminismControl(
            name: "fresh home",
            setting: "HOME, CFFIXED_USER_HOME and TMPDIR new for every test process; on macOS Foundation's "
                + "temporary directory and UserDefaults stay the developer's own, so state a test writes there "
                + "carries over between arms and runs and stays on the machine (NFR-5 not met for them)",
            mayMask: "tests that depend on the developer's own home files or Keychain items"
        ),
        DeterminismControl(
            name: "parallelism",
            setting: "as the project configures it; XCTest with --parallel in every arm (EX-12)",
            mayMask: "concurrency bugs the configured scheduling does not trigger"
        ),
    ]

    /// The whole environment of one test process, with its own home and temporary directory.
    static func testEnvironment(home: String, temporary: String) -> [String: String] {
        let inherited = ProcessInfo.processInfo.environment
        var environment: [String: String] = [:]
        for name in passedThrough {
            environment[name] = inherited[name]
        }
        environment["PATH"] = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        environment["HOME"] = home
        environment["CFFIXED_USER_HOME"] = home
        environment["TMPDIR"] = temporary.hasSuffix("/") ? temporary : temporary + "/"
        environment.merge(pinned) { _, pinned in pinned }
        return environment
    }
}
