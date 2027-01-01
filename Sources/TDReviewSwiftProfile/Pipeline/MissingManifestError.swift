/// D23: the package path has no `Package.swift` at either revision. A usage error: the CLI
/// reports it and exits with `ExitStatus.usageOrConfigError` (RP-8).
public struct MissingManifestError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The package directory relative to the repository root; `""` for the root.
    public var packagePrefix: String

    /// The error for the package directory `packagePrefix`.
    public init(packagePrefix: String) {
        self.packagePrefix = packagePrefix
    }

    /// `no Package.swift at <prefix> in base or head (D23)`; the root is written as `.`.
    public var description: String {
        "no Package.swift at \(packagePrefix.isEmpty ? "." : packagePrefix) in base or head (D23)"
    }
}
