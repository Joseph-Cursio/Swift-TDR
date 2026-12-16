/// How XCTest spells its console lines (SW-3, SW-26, E112). Chosen by platform, never guessed from
/// the text: a test may print lines that look like the other platform's.
public enum XCTestConsoleDialect: Hashable, Sendable {
    /// Apple's XCTest: `-[Module.Class method]`.
    case darwin
    /// swift-corelibs-xctest (Linux): `Class.method`, without the module.
    case corelibs

    /// The dialect of the XCTest that `swift test` runs on this machine.
    public static var host: Self {
        #if canImport(Darwin)
        .darwin
        #else
        .corelibs
        #endif
    }
}
