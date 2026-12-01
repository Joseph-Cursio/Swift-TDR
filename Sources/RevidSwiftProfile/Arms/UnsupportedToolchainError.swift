import Foundation

/// The toolchain has no event stream version revid reads (SW-2).
public struct UnsupportedToolchainError: Error, Equatable, LocalizedError {
    public var versionLine: String

    public init(versionLine: String) {
        self.versionLine = versionLine
    }

    public var errorDescription: String? {
        "no supported Swift Testing event stream version for this toolchain (\(versionLine)); "
            + "revid reads versions " + SwiftTestingStreamVersion.supported.sorted().joined(separator: ", ")
    }
}
