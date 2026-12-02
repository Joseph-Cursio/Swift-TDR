extension PRReportSchema {
    /// NFR-1, NFR-15, SM-8 (E94): the run's timing block, the one part of a document that differs
    /// between two runs of the same commits.
    static var timing: [String: JSONValue] {
        let seconds = JSONValue.object(["type": .string("number"), "minimum": .integer(0)])
        let phase = Schema.ref("TimedPhase")
        let channels = Schema.array(Schema.ref("TimedChannel"))
        return [
            "Timing": Schema.object(
                "NFR-1, NFR-15, SM-8: wall seconds from a monotonic clock, kept apart from the byte-identical "
                    + "report; absent when nothing was measured. suspended_seconds (E95): the time the machine slept "
                    + "inside the total, present only when the run slept.",
                [
                    "total_seconds": .required(seconds),
                    "classification_seconds": .required(seconds),
                    "findings_seconds": .required(seconds),
                    "head_build_test_seconds": .optional(seconds),
                    "multiplier": .optional(seconds),
                    "suspended_seconds": .optional(seconds),
                    "arms": .required(Schema.array(Schema.ref("TimedArm"))),
                ]
            ),
            "TimedArm": Schema.object("One arm's phases; each is booked to the arm whose test tree it served.", [
                "arm": .required(Schema.cases(Arm.self)),
                "seconds": .required(seconds),
                "export": .required(phase),
                "resolution": .required(phase),
                "swap": .required(phase),
                "build": .required(phase),
                "repair_rounds": .required(Schema.count),
                "rebuild": .required(phase),
                "tests": .required(channels),
                "selection_tests": .required(channels),
                "reruns": .required(phase),
                "repeats": .required(phase),
            ]),
            "TimedPhase": Schema.object("A phase's wall seconds and how many times it ran.", [
                "seconds": .required(seconds),
                "times": .required(Schema.count),
            ]),
            "TimedChannel": Schema.object("One channel's test invocations.", [
                "channel": .required(Schema.string),
                "seconds": .required(seconds),
                "times": .required(Schema.count),
            ]),
        ]
    }
}
