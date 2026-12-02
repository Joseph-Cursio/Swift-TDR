/// SW-20, E16, E95: the supervision loop's deadlines, read from ``SupervisionClock`` readings: when
/// the session is listed again, when nothing has happened for the inactivity timeout (the command's
/// descendants are killed) and when a command still running a grace period later is killed with
/// its whole session.
struct Watchdog {
    /// What the loop does after a reading.
    enum Action: Equatable {
        /// Nothing to kill yet.
        case wait
        /// The timeout passed: kill every member but the leader.
        case killDescendants
        /// The grace period after that passed too: kill the whole session.
        case killSession
    }

    /// Seconds without activity before the descendants are killed (`nil`: never).
    let timeout: Double?
    let gracePeriod: Double
    let scanInterval: Double
    private var lastActivity: Double
    private var lastScan: Double?
    /// When the timeout passed, if it did.
    private(set) var firedAt: Double?

    init(timeout: Double?, gracePeriod: Double, scanInterval: Double, start: Double) {
        self.timeout = timeout
        self.gracePeriod = gracePeriod
        self.scanInterval = scanInterval
        self.lastActivity = start
    }

    /// The timeout passed at some reading.
    var fired: Bool { firedAt != nil }

    /// Output, growth of an activity file or a change in the session's processes, at `now`.
    mutating func activity(at now: Double) {
        lastActivity = now
    }

    /// Whether the session is due to be listed at `now` (the first reading always is); a due scan
    /// is recorded.
    mutating func scanDue(at now: Double) -> Bool {
        if let lastScan, now - lastScan < scanInterval {
            return false
        }
        lastScan = now
        return true
    }

    /// What to kill at `now`: the descendants once, when the timeout passes; the session at every
    /// reading more than the grace period after that.
    mutating func action(at now: Double) -> Action {
        if let firedAt {
            return now - firedAt > gracePeriod ? .killSession : .wait
        }
        guard let timeout, now - lastActivity > timeout else {
            return .wait
        }
        firedAt = now
        return .killDescendants
    }
}
