import TDReviewCore

/// NFR-15, SM-8 (E94): the wall seconds of a runner's `swift test` processes since the pipeline last
/// took them, by what each process was for. The pipeline books them to its ``ArmTiming``.
struct TestProcessTiming: Equatable {
    /// What a test process is for.
    enum Activity: Equatable {
        /// A channel's run of the tree or a selection (EX-2).
        case run
        /// EX-9: a test alone, or the rest together again.
        case rerun
        /// EX-5 phase 2: a repeat, alone in a fresh process.
        case repeated
    }

    /// Per channel (the framework the invocation ran).
    var runs: [String: PhaseTime] = [:]
    var reruns = PhaseTime()
    var repeats = PhaseTime()

    mutating func record(_ seconds: Double, channel: String, activity: Activity) {
        switch activity {
        case .run: runs[channel, default: PhaseTime()].add(seconds)
        case .rerun: reruns.add(seconds)
        case .repeated: repeats.add(seconds)
        }
    }
}

extension ArmTiming {
    /// Books a runner's processes: its runs as the arm's own test run, or, for a pure arm rerunning
    /// its hybrid partner's selection, as ``selectionTests`` (EX-6).
    mutating func absorb(_ processes: TestProcessTiming, asSelection: Bool) {
        for (channel, time) in processes.runs {
            if asSelection {
                selectionTests[channel, default: PhaseTime()] += time
            } else {
                tests[channel, default: PhaseTime()] += time
            }
        }
        reruns += processes.reruns
        repeats += processes.repeats
    }
}
