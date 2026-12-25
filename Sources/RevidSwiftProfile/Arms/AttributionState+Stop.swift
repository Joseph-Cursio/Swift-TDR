extension AttributionState {
    /// E101, E120: a crashed group is halved while it is above `splitAbove` or larger than the budget can run
    /// alone; a stopped one only in the second case, and only when halving can end with a part it can.
    func shouldHalve(_ group: AttributionGroup) -> Bool {
        let count = group.tests.count
        guard group.halvable, count > 1, left >= 3 else {
            return false
        }
        if group.stopped {
            return count > left - 1 && canNarrow(count)
        }
        return count > splitAbove || count > left - 1
    }

    /// E120: whether halving a group of `count`, two processes a level, reaches a part whose tests the budget
    /// can still run alone. Otherwise it would spend the processes that could have run the hang alone, and only
    /// an alone run gives TIMEOUT.
    private func canNarrow(_ count: Int) -> Bool {
        var (part, budget) = (count, left)
        while part > budget - 1 {
            guard budget >= 3 else {
                return false
            }
            budget -= 2
            part = (part + 1) / 2
        }
        return true
    }

    /// E120: after a stopped group of `count` was halved, the groups its halves queued from `queued` on. When
    /// more than one part hung, halving narrows nothing at the watchdog's price: their tests run alone. When none
    /// did, no smaller group shows the hang, and a warning says so.
    mutating func settleStop(of count: Int, from queued: Int) {
        let hung = groups.indices.suffix(from: queued).filter { groups[$0].stopped }
        if hung.count > 1 {
            for index in hung {
                groups[index].halvable = false
            }
        } else if groups.count == queued {
            phase.warnings.append(CrashAttribution.stopNotReproducedWarning(count))
        }
    }
}
