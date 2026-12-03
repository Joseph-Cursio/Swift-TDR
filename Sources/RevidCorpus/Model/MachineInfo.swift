/// The machine a build batch ran on, for `build-timing.json` (measurements only, NFR-1).
public struct MachineInfo: Codable, Hashable, Sendable {
    /// `sysctl -n hw.model`.
    public var model: String?
    /// `sysctl -n hw.ncpu`.
    public var cpuCount: Int?
    /// `sw_vers -buildVersion`.
    public var osBuild: String?

    /// A machine of the given values.
    public init(model: String?, cpuCount: Int?, osBuild: String?) {
        self.model = model
        self.cpuCount = cpuCount
        self.osBuild = osBuild
    }
}
