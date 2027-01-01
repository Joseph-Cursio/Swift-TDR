import Foundation

/// The toolchain has no event stream version TD-Review reads (SW-2).
public struct UnsupportedToolchainError: Error, Equatable, LocalizedError {
    public var versionLine: String

    public init(versionLine: String) {
        self.versionLine = versionLine
    }

    public var errorDescription: String? {
        "no supported Swift Testing event stream version for this toolchain (\(versionLine)); "
            + "TD-Review reads versions " + SwiftTestingStreamVersion.supported.sorted().joined(separator: ", ")
    }
}
