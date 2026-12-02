public extension PRReportDocument {
    /// NFR-1, NFR-15, SM-8 (E94): the run's timing block (``RunTiming``), written as its own top-level
    /// object so a comparison of two runs drops one key (`jq 'del(.timing)'`). Seconds are rounded to
    /// the millisecond, the multiplier to two decimals.
    struct Timing: Hashable, Sendable, Encodable {
        public var totalSeconds: Double
        public var classificationSeconds: Double
        public var findingsSeconds: Double
        /// SM-8's denominator, from R11; absent when R11 did not build and run its tests.
        public var headBuildTestSeconds: Double?
        /// SM-8: total ÷ head build+test; absent without a head build+test.
        public var multiplier: Double?
        /// E95: the seconds the machine slept inside the total; absent when the run did not sleep.
        public var suspendedSeconds: Double?
        /// The tier's arms, in arm order.
        public var arms: [TimedArm]

        init(_ timing: RunTiming) {
            totalSeconds = Self.rounded(timing.totalSeconds)
            classificationSeconds = Self.rounded(timing.classificationSeconds)
            findingsSeconds = Self.rounded(timing.findingsSeconds)
            headBuildTestSeconds = timing.headBuildTestSeconds.map(Self.rounded)
            multiplier = timing.multiplier.map { ($0 * 100).rounded() / 100 }
            suspendedSeconds = timing.suspendedSeconds.map(Self.rounded)
            arms = timing.arms.map(TimedArm.init)
        }

        /// To the millisecond.
        static func rounded(_ seconds: Double) -> Double {
            (seconds * 1_000).rounded() / 1_000
        }
    }

    /// One arm's phases (``ArmTiming``).
    struct TimedArm: Hashable, Sendable, Encodable {
        public var arm: Arm
        public var seconds: Double
        public var export: TimedPhase
        public var resolution: TimedPhase
        public var swap: TimedPhase
        public var build: TimedPhase
        public var repairRounds: Int
        public var rebuild: TimedPhase
        /// The arm's own test run, per channel, sorted by channel.
        public var tests: [TimedChannel]
        /// EX-6: a pure arm's runs of its hybrid partner's selection, per channel.
        public var selectionTests: [TimedChannel]
        public var reruns: TimedPhase
        public var repeats: TimedPhase

        init(_ arm: ArmTiming) {
            self.arm = arm.arm
            seconds = Timing.rounded(arm.seconds)
            export = TimedPhase(arm.export)
            resolution = TimedPhase(arm.resolution)
            swap = TimedPhase(arm.swap)
            build = TimedPhase(arm.build)
            repairRounds = arm.repairRounds
            rebuild = TimedPhase(arm.rebuild)
            tests = ArmTiming.ordered(arm.tests).map { TimedChannel(channel: $0.channel, $0.time) }
            selectionTests = ArmTiming.ordered(arm.selectionTests).map { TimedChannel(channel: $0.channel, $0.time) }
            reruns = TimedPhase(arm.reruns)
            repeats = TimedPhase(arm.repeats)
        }
    }

    /// A phase's seconds and how many processes, swaps or builds it ran (``PhaseTime``).
    struct TimedPhase: Hashable, Sendable, Encodable {
        public var seconds: Double
        public var times: Int

        init(_ time: PhaseTime) {
            seconds = Timing.rounded(time.seconds)
            times = time.times
        }
    }

    /// One channel's test invocations.
    struct TimedChannel: Hashable, Sendable, Encodable {
        public var channel: String
        public var seconds: Double
        public var times: Int

        init(channel: String, _ time: PhaseTime) {
            self.channel = channel
            seconds = Timing.rounded(time.seconds)
            times = time.times
        }
    }
}
