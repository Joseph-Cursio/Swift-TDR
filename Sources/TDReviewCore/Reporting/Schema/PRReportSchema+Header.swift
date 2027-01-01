extension PRReportSchema {
    /// EX-6, E92: an arm's `selection`, absent on a pure arm whose own tree did not rebuild.
    static let armSelectionDescription = "A hybrid's own selection, or the selection a pure arm ran for its "
        + "hybrid partner (EX-6); absent on a pure arm whose own test tree did not rebuild to rerun it, whose "
        + "run: selection cells read INFRA (E92)."

    /// RP-1's header: versions, commits, tier, arms, repetition, controls, rules, linkage.
    static var header: [String: JSONValue] {
        let strings = Schema.array(Schema.string)
        return [
            "NamedVersion": Schema.object("A tool or profile and its version.", [
                "name": .required(Schema.string),
                "version": .optional(Schema.string),
            ]),
            "Commit": Schema.object("A commit and how it was chosen.", [
                "sha": .required(Schema.string),
                "selection": .required(Schema.string),
            ]),
            "Arm": Schema.object("One arm as it ran (RP-1, EX-3, EX-4, EX-6, EX-9, EX-10) and its key (IN-2).", [
                "arm": .required(Schema.cases(Arm.self)),
                "key": .required(Schema.string),
                "production_key": .required(Schema.string),
                "test_key": .required(Schema.string),
                "resolution_cutoff": .optional(Schema.string),
                "status": .required(Schema.cases(ArmStatus.self)),
                "status_detail": .optional(Schema.string),
                "channels": .required(strings),
                "fingerprint": .required(Schema.array(Schema.object("A fingerprint field (EX-10).", [
                    "name": .required(Schema.string),
                    "value": .required(Schema.string),
                ]))),
                "tests_read": .required(Schema.count),
                "isolated_reruns": .required(Schema.count),
                "unreproduced_crash": .required(Schema.described(
                    Schema.boolean,
                    "True when CR1 fired for this arm (E101): a crashed test process of its own run, or of its run "
                        + "of a hybrid's selection (EX-6), whose running tests were all rerun alone or given an "
                        + "outcome in a smaller group, none crashing alone."
                )),
                "warnings": .required(strings),
                "build_diagnostics": .required(Schema.array(Schema.ref("Issue"))),
                // NO-2, E93: a failed build's bounded log, once per arm, not in its DNC(target) cells.
                "build_log": .optional(Schema.string),
                "selection": .optional(Schema.object(Self.armSelectionDescription, [
                    "hybrid": .required(Schema.cases(Arm.self)),
                    "keys": .required(Schema.array(Schema.ref("TestKey"))),
                    "is_full": .required(Schema.boolean),
                ])),
                "repair": .optional(Schema.ref("Repair")),
                "overlay": .optional(Schema.object("A hybrid's overlay (SW-8, SW-9).", [
                    "swapped": .required(strings),
                    "loose_paths": .required(Schema.count),
                    "emptied": .required(strings),
                    "gated": .required(Schema.array(Schema.object("A HARNESS-INCOMPATIBLE target.", [
                        "name": .required(Schema.string),
                        "reason": .required(Schema.string),
                    ]))),
                ])),
            ]),
            "Repair": Schema.object("EX-4's repair rounds and failed targets.", [
                "rounds": .required(Schema.array(Schema.object("One repair round.", [
                    "number": .required(Schema.count),
                    "target": .optional(Schema.string),
                    "excluded": .required(strings),
                    "left_out": .required(Schema.array(Schema.object("A test left out of its file (E145).", [
                        "test": .required(Schema.string),
                        "file": .required(Schema.string),
                    ]))),
                    "diagnostics": .required(Schema.count),
                ]))),
                "failed_targets": .required(Schema.array(Schema.object("A DNC(target).", [
                    "target": .required(Schema.string),
                    "reason": .required(Schema.string),
                ]))),
            ]),
            "Linkage": Schema.object("WL-1's linkage as it ran.", [
                "state": .required(Schema.oneOf(["built", "not-built"])),
                "reason": .optional(Schema.string),
                "disclosures": .required(strings),
                "module_reach": .optional(Schema.array(Schema.object("A test module's production reach (C4).", [
                    "module": .required(Schema.string),
                    "reaches": .required(strings),
                ]))),
            ]),
            "Header": headerObject,
        ]
    }

    private static var headerObject: JSONValue {
        let strings = Schema.array(Schema.string)
        return Schema.object("RP-1's provenance header.", [
            "tool": .required(Schema.ref("NamedVersion")),
            "profile": .optional(Schema.ref("NamedVersion")),
            "base": .required(Schema.ref("Commit")),
            "head": .required(Schema.ref("Commit")),
            "package_path": .required(Schema.string),
            "tier": .required(.object([
                "type": .string("integer"), "enum": .array(Tier.allCases.map { .integer($0.rawValue) }),
            ])),
            "arms": .required(Schema.array(Schema.ref("Arm"))),
            "repetition": .required(Schema.object("EX-5's protocol as run, with RP-1's detection power.", [
                "runs": .required(Schema.count),
                "repeated_rows": .required(Schema.count),
                "hybrid_runs": .required(Schema.count),
                "fresh_process": .required(Schema.boolean),
                "detection_power": .required(Schema.string),
            ])),
            "determinism_controls": .required(Schema.array(Schema.object("A pinned control (EX-11).", [
                "name": .required(Schema.string),
                "setting": .required(Schema.string),
                "may_mask": .required(Schema.string),
            ]))),
            "rule_table": .optional(Schema.object("The rule table's fingerprint (RP-1, NZ-4).", [
                "fingerprint": .required(Schema.string),
                "measured": .required(Schema.boolean),
            ])),
            "disabled_rules": .required(Schema.array(Schema.object("Rules disabled, with scope and reason.", [
                "rules": .required(Schema.array(Schema.cases(RuleID.self))),
                "scope": .required(Schema.string),
                "reason": .required(Schema.string),
            ]))),
            "linkage": .optional(Schema.ref("Linkage")),
            "config": .optional(Schema.object("CF-3: the configuration file and each key's value and source (1.1).", [
                "file": .required(Schema.string),
                "entries": .required(Schema.array(Schema.object("One key as the run resolved it.", [
                    "key": .required(Schema.oneOf(TDReviewConfig.keys)),
                    "values": .required(strings),
                    "source": .required(Schema.string),
                ]))),
            ])),
            "disclosures": .required(strings),
            "warnings": .required(strings),
        ])
    }
}
