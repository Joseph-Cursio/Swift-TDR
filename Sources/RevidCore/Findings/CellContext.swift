/// What a cell view needs beside the cell: the tier, the arms' notes and the channel's
/// failure-site capability (E39, E40).
public struct CellContext: Hashable, Sendable {
    public var tier: Tier
    public var assertionSite: Bool
    /// Arm → why it did not run, for arms whose status is `notRun`.
    public var notRunDetails: [Arm: String]

    public init(tier: Tier, assertionSite: Bool, notRunDetails: [Arm: String] = [:]) {
        self.tier = tier
        self.assertionSite = assertionSite
        self.notRunDetails = notRunDetails
    }

    func armDetail(_ arm: Arm) -> String? {
        notRunDetails[arm]
    }
}
