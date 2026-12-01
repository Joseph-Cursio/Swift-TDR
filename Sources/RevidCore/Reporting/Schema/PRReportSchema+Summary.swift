extension PRReportSchema {
    /// The headline, TQ-6's lead and TQ-1's block (FI-10, RP-2, TQ-1, TQ-5, TQ-6).
    static var summary: [String: JSONValue] {
        let levels = Schema.array(Schema.ref("LevelCount"))
        let rules = Schema.array(Schema.cases(RuleID.self))
        return [
            "Headline": Schema.object("FI-10 and RP-2: k by level, n, the level counts and held.", [
                "base_broken": .optional(Schema.string),
                "changed": .optional(Schema.count),
                "total": .required(Schema.count),
                "changed_by_level": .required(levels),
                "level_counts": .required(levels),
                "held": .required(Schema.count),
                "held_passed_or_skipped": .required(Schema.count),
                "other_neutral": .required(Schema.count),
                "discriminating": .required(Schema.count),
                "s4_excluded": .required(Schema.count),
                "removed_target_rows": .required(Schema.count),
            ]),
            "Lead": Schema.object("TQ-6: which of the table and the hunk view leads, and why.", [
                "view": .required(Schema.cases(LeadView.self)),
                "discriminating": .required(Schema.count),
                "discriminating_rules": .required(rules),
                "flipped": .required(Schema.count),
                "flipped_rules": .required(rules),
                "base_broken": .required(Schema.boolean),
            ]),
            "TestQuality": Schema.object("TQ-1's block: counts with their rules, never a score (TQ-5).", [
                "population": .required(Schema.count),
                "buckets": .required(Schema.array(Schema.object("One TQ-1 bucket.", [
                    "bucket": .required(Schema.cases(TestQualityBucket.self)),
                    "count": .required(Schema.count),
                    "rules": .required(Schema.array(Schema.string)),
                    "randomised": .required(Schema.count),
                    "trial_budgets": .required(Schema.array(Schema.optionalCount)),
                ]))),
                "removed": .required(Schema.object("Guarantees removed: dropped and silenced rows by X-rule.", [
                    "count": .required(Schema.count),
                    "rules": .required(rules),
                    "indeterminate": .required(Schema.count),
                ])),
                "mutation": .required(Schema.string),
            ]),
        ]
    }
}
