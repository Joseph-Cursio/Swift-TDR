import Foundation

/// NFR-1, NFR-15, SM-8 (E94): the timing block, last in the text report and the Markdown comment.
/// Everything before ``heading`` is byte-identical across runs of the same commits; the block is
/// not, so a comparison of two runs drops it (from ``heading`` to the end).
public enum TimingRenderer {
    /// The block's first line.
    public static let heading = "Timing (wall clock, which differs from run to run, so it stands apart from the "
        + "report above, NFR-1):"

    /// What the total alone stands behind in a report with the shortened provenance (E136).
    public static let shortHeading = "Time, which differs from run to run:"

    /// The block: the heading, one line per arm, then the run's totals (with the time the machine
    /// slept, E95) and SM-8's multiplier.
    public static func lines(_ timing: RunTiming) -> [String] {
        var lines = [heading]
        lines += timing.arms.map { "  " + armLine($0) }
        lines.append("  classification \(seconds(timing.classificationSeconds)), findings "
            + "\(seconds(timing.findingsSeconds)), other \(seconds(timing.otherSeconds))")
        lines.append("  total \(seconds(timing.totalSeconds))")
        if let suspended = timing.suspendedSeconds {
            lines.append("  asleep \(seconds(suspended)) of the total: the machine slept during the run, and the "
                + "phases running then count it; the watchdog does not (SW-20, E95)")
        }
        if let head = timing.headBuildTestSeconds {
            lines.append("  head build+test \(seconds(head)) (R11's resolution, first build and own test run, "
                + "in a fresh build directory; NFR-15, SM-8)")
        } else {
            lines.append("  head build+test: not measured, since R11 did not build and run its tests (SM-8)")
        }
        if let multiplier = timing.multiplier {
            lines.append("  multiplier " + String(format: "%.2f", multiplier) + "× (total ÷ head build+test, SM-8)")
        }
        return lines
    }

    /// `R11 95.2 s: export 0.4 s, build 80.1 s (3 builds), swift-testing 10.2 s (1 run)`.
    static func armLine(_ arm: ArmTiming) -> String {
        let label = "\(arm.arm.rawValue) \(seconds(arm.seconds))"
        let phases = phaseParts(arm)
        return phases.isEmpty ? "\(label): nothing ran" : "\(label): " + phases.joined(separator: ", ")
    }

    /// The arm's phases that ran, in the order they run: export, resolution, swap, build, the
    /// test runs, the selection runs, the re-entry builds, the reruns and the repeats.
    static func phaseParts(_ arm: ArmTiming) -> [String] {
        var parts: [String] = []
        if !arm.export.isEmpty { parts.append("export \(seconds(arm.export.seconds))") }
        if !arm.resolution.isEmpty { parts.append("resolution \(seconds(arm.resolution.seconds))") }
        if !arm.swap.isEmpty { parts.append(part("swap", arm.swap, "swap")) }
        if !arm.build.isEmpty {
            let rounds = arm.repairRounds > 0 ? ", " + counted(arm.repairRounds, "repair round") : ""
            parts.append("build \(seconds(arm.build.seconds)) (\(counted(arm.build.times, "build"))\(rounds))")
        }
        for (channel, time) in ArmTiming.ordered(arm.tests) where !time.isEmpty {
            parts.append(part(channel, time, "run"))
        }
        for (channel, time) in ArmTiming.ordered(arm.selectionTests) where !time.isEmpty {
            parts.append(part("\(channel) selection", time, "run"))
        }
        if !arm.rebuild.isEmpty { parts.append(part("rebuild after swap", arm.rebuild, "build")) }
        if !arm.reruns.isEmpty { parts.append(part("EX-9 reruns", arm.reruns, "process")) }
        if !arm.repeats.isEmpty { parts.append(part("EX-5 repeats", arm.repeats, "process")) }
        return parts
    }

    static func part(_ label: String, _ time: PhaseTime, _ noun: String) -> String {
        "\(label) \(seconds(time.seconds)) (\(counted(time.times, noun)))"
    }

    /// `1 run`, `2 runs`, `3 processes`.
    static func counted(_ count: Int, _ noun: String) -> String {
        let plural = noun.hasSuffix("s") ? noun + "es" : noun + "s"
        return "\(count) \(count == 1 ? noun : plural)"
    }

    /// `12.3 s`.
    static func seconds(_ value: Double) -> String {
        String(format: "%.1f s", value)
    }
}
