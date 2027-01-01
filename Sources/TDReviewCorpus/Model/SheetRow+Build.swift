/// The run sheet's build columns.
public extension SheetRow {
    /// The build status a row shows for an entry recorded for another landed pair than the screen's:
    /// its status and causes describe that other pair.
    static let stalePairStatus = "stale-pair"

    /// Fills the build columns from `entry`; a `stale` entry (built on another landed pair) reads
    /// ``stalePairStatus`` with no causes.
    mutating func apply(_ entry: BuildEntry, stale: Bool = false) {
        guard !stale else {
            buildStatus = Self.stalePairStatus
            causeBase = ""
            causeHead = ""
            return
        }
        buildStatus = entry.status.rawValue
        causeBase = entry.causeBase?.rawValue ?? ""
        causeHead = entry.causeHead?.rawValue ?? ""
    }
}
