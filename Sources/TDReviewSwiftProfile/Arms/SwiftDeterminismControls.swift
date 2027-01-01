import Foundation
import TDReviewCore

/// EX-11, §12.6: the controls pinned in every test process, and the environment it gets.
public enum SwiftDeterminismControls {
    /// Variables pinned in every arm and rerun. `LC_ALL` is `C` (E105): the one locale POSIX guarantees,
    /// and what the C library used anyway under §12.6's `en_US_POSIX`, which is not a C-library locale on
    /// macOS (glibc ships none either; SW-26, not measured). Foundation's `Locale.current` does not
    /// follow it on macOS (E102).
    public static let pinned: [String: String] = [
        "SWIFT_DETERMINISTIC_HASHING": "1",
        "TZ": "UTC",
        "LC_ALL": "C",
    ]

    /// Variables passed through from TD-Review's own environment: what finds the toolchain, and
    /// nothing else, so no credential reaches a test (NFR-13; a build: ``SwiftBuildEnvironment``).
    static let passedThrough = [
        "PATH", "DEVELOPER_DIR", "TOOLCHAINS", "SDKROOT", "USER", "LOGNAME",
        "SWIFTLY_HOME_DIR", "SWIFTLY_BIN_DIR", "SWIFTLY_TOOLCHAINS_DIR",
    ]
    /// `PATH` when TD-Review's own environment has none.
    static let defaultPath = "/usr/bin:/bin:/usr/sbin:/sbin"

    /// The controls with what each can mask, for the header (EX-11).
    public static let controls: [DeterminismControl] = [
        DeterminismControl(
            name: "deterministic hashing",
            setting: "SWIFT_DETERMINISTIC_HASHING=1",
            mayMask: "real Set and Dictionary order dependence"
        ),
        DeterminismControl(
            name: "time zone and locale",
            setting: "TZ=UTC, LC_ALL=C",
            mayMask: "locale and time-zone bugs; Foundation's Locale.current does not follow LC_ALL on macOS "
                + "(the fingerprint's locale is Locale.current as a probe process in the tests' environment reads "
                + "it), and AppleLocale is not pinned"
        ),
        DeterminismControl(
            name: "fresh home",
            setting: "HOME, CFFIXED_USER_HOME and TMPDIR new for every test process, on macOS with the home's own "
                + "empty keychain as its default (E109); on macOS Foundation's temporary directory and UserDefaults "
                + "stay the developer's own, so state a test writes there carries over between arms and runs and "
                + "stays on the machine (NFR-5 not met for them)",
            mayMask: "tests that depend on the developer's own home files or Keychain items"
        ),
        DeterminismControl(
            name: "parallelism",
            setting: "as the project configures it; XCTest with --parallel in every arm (EX-12)",
            mayMask: "concurrency bugs the configured scheduling does not trigger"
        ),
    ]

    /// Names `.td-review.yml` may not pin (E61): the profile's own pins, what finds the toolchain,
    /// and the fresh home, sorted.
    public static let reservedNames = Set(
        Array(pinned.keys) + passedThrough + ["HOME", "CFFIXED_USER_HOME", "TMPDIR"]
    ).sorted()

    /// CF-1 (E61): refuses a file that pins a variable the profile sets itself.
    ///
    /// - Throws: ``ConfigError`` naming the file's first reserved variable and its line.
    public static func checkConfigured(_ config: TDReviewConfig, origin: String) throws {
        let lines = config.pinnedLines
        let reserved = config.pinned.keys.filter(reservedNames.contains)
        if let name = reserved.min(by: { (lines[$0] ?? 0, $0) < (lines[$1] ?? 0, $1) }) {
            throw ConfigError(
                origin: origin,
                message: "`pinned` cannot set \(name): TD-Review sets it in every test process (EX-11); "
                    + "reserved: \(reservedNames.joined(separator: ", "))",
                line: lines[name]
            )
        }
    }

    /// EX-11: the profile's controls, then one for the variables `.td-review.yml` pins (E61).
    public static func controls(configured: [String: String]) -> [DeterminismControl] {
        guard !configured.isEmpty else {
            return controls
        }
        let setting = configured.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", ")
        return controls + [
            DeterminismControl(
                name: "configured variables (CF-1)",
                setting: setting,
                mayMask: "whatever these variables' other values would expose; TD-Review does not assess it"
            ),
        ]
    }

    /// The whole environment of one test process, with its own home and temporary directory, and
    /// the variables `.td-review.yml` pins (`configured`, never a reserved name: ``checkConfigured(_:origin:)``).
    static func testEnvironment(
        home: String, temporary: String, configured: [String: String] = [:]
    ) -> [String: String] {
        let inherited = ProcessInfo.processInfo.environment
        var environment: [String: String] = [:]
        for name in passedThrough {
            environment[name] = inherited[name]
        }
        environment["PATH"] = environment["PATH"] ?? defaultPath
        environment["HOME"] = home
        environment["CFFIXED_USER_HOME"] = home
        environment["TMPDIR"] = temporary.hasSuffix("/") ? temporary : temporary + "/"
        environment.merge(configured) { own, _ in own }
        environment.merge(pinned) { _, pinned in pinned }
        return environment
    }
}
