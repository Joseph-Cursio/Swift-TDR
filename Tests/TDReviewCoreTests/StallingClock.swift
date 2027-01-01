import Foundation
import Synchronization
@testable import TDReviewCore

/// E95: a supervision clock that follows `SuspendingClock` except while it is stalled, as the
/// suspending clock stalls while the machine sleeps and the continuous clock (and `Date`) runs on.
final class StallingClock: Sendable {
    private struct State {
        var stalledAt: Double?
        var stalled = 0.0
    }

    private let origin = SuspendingClock.now
    private let state = Mutex(State())

    private var real: Double {
        RunClock.seconds(origin.duration(to: SuspendingClock.now))
    }

    /// Stalls after `delay` seconds for `duration` seconds, on a thread of its own.
    func stall(after delay: Double, for duration: Double) {
        Thread.detachNewThread { [self] in
            Thread.sleep(forTimeInterval: delay)
            let start = real
            state.withLock { $0.stalledAt = start }
            Thread.sleep(forTimeInterval: duration)
            let end = real
            state.withLock { $0.stalledAt = nil; $0.stalled += end - start }
        }
    }

    var clock: SupervisionClock {
        SupervisionClock { [self] in
            let reading = real
            return state.withLock { ($0.stalledAt ?? reading) - $0.stalled }
        }
    }
}
