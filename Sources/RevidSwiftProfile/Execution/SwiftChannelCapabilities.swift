import RevidCore

/// §11.2 capability flags of the Swift profile's result channels.
public enum SwiftChannelCapabilities {
    /// The Swift Testing event stream at 6.3 / 6.4 (SW-1, E4). `assertionSite` needs the arm's
    /// inventory (``FailureSiteLocator``); without one it is false.
    public static func swiftTesting(assertionSite: Bool) -> CapabilityFlags {
        CapabilityFlags(
            reportsSkipped: true,
            reportsExpectedFailure: true,
            reportsXPass: true,
            caseIdentity: false,
            excludeGranularity: .file,
            assertionSite: assertionSite,
            // E4: stable versions carry no backtrace; version 0's `_backtrace` is raw addresses.
            stackFrames: false,
            inProcessParallelism: true,
            isolatedRun: true
        )
    }

    /// XCTest under SwiftPM, read from `--parallel` xUnit plus the console (SW-3, E9).
    public static func xctestSwiftPM(assertionSite: Bool) -> CapabilityFlags {
        CapabilityFlags(
            reportsSkipped: false,
            reportsExpectedFailure: false,
            // E9: only a strict `XCTExpectFailure` that matched nothing is reported.
            reportsXPass: false,
            caseIdentity: false,
            excludeGranularity: .file,
            assertionSite: assertionSite,
            stackFrames: false,
            // `--parallel` runs each XCTest test in a process of its own.
            inProcessParallelism: false,
            isolatedRun: true
        )
    }
}
