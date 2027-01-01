/// SW-2: the event stream version TD-Review asks each toolchain for, and the versions it reads.
public enum SwiftTestingStreamVersion {
    /// Stable versions with `isFailure`, `severity` and `testCancelled` (verified by the M0
    /// probe on Swift 6.4, `Probes/StreamProbe`). Version 0 is unstable and not read (E4).
    public static let supported: Set<String> = ["6.3", "6.4"]

    /// The version passed as `--event-stream-version` for a toolchain `major.minor`: its own
    /// version where supported. Later toolchains still serve 6.4.
    public static func pinned(forToolchain toolchain: String) -> String? {
        let version = majorMinor(toolchain)
        if supported.contains(version) { return version }
        let parts = version.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 2, (parts[0], parts[1]) > (6, 4) else {
            return nil
        }
        return "6.4"
    }

    /// `6.4.0` → `6.4`.
    static func majorMinor(_ version: String) -> String {
        version.split(separator: ".").prefix(2).joined(separator: ".")
    }
}
