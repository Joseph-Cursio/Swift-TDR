/// E121: rerun processes beyond the budget, for a run the watchdog stopped or that wrote no results, when tests
/// it left would otherwise read UNATTRIBUTED because the budget ran out. A test that finishes alone costs a second
/// or two, a stop the watchdog's time (120 s by default), so stops have a limit of their own. One allowance per
/// ``SwiftArmRunner/run(selection:preassigned:)`` call.
struct RerunOvertime: Hashable, Sendable {
    /// Rerun processes of any kind.
    var processes: Int
    /// Overtime ends once this many of its processes were stopped by the watchdog.
    var stops: Int

    static let zero = Self(processes: 0, stops: 0)

    var isAvailable: Bool { processes > 0 && stops > 0 }

    /// One process ran, and the watchdog stopped it or not.
    mutating func spend(stopped: Bool) {
        processes -= 1
        stops -= stopped ? 1 : 0
    }
}
