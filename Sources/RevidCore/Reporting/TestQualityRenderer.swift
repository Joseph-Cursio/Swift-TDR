/// TQ-1 and TQ-4 (E49): counts with their denominator and the rules behind them; never a score.
public enum TestQualityRenderer {
    static let prefix = "Test quality: "

    /// TQ-1: the test-quality line and the mutation line beneath it (TQ-4).
    public static func lines(_ block: TestQualityBlock) -> [String] {
        let indent = String(repeating: " ", count: prefix.count)
        guard block.population > 0 else {
            var first = prefix + "no new or modified tests: any test-first reading rests on unchanged tests only"
            if let removed = removedSegment(block.removed) {
                first += " · " + removed
            }
            return [first, indent + block.mutation]
        }
        var segments: [String] = []
        for bucket in block.buckets where !bucket.isEmpty {
            let denominator = segments.isEmpty ? " of \(block.population)" : ""
            segments.append("\(bucket.count)\(denominator) \(bucket.bucket.phrase) (\(details(bucket)))")
        }
        if let removed = removedSegment(block.removed) {
            segments.append(removed)
        }
        return [prefix + "new/modified tests: " + segments.joined(separator: " · "), indent + block.mutation]
    }

    /// The rules, then the randomised rows' trial budgets (TQ-1's sampled wording).
    static func details(_ bucket: TestQualityBucketCount) -> String {
        let rules = bucket.rules.joined(separator: ", ")
        guard bucket.randomised > 0 else {
            return rules
        }
        let budgets = TrialBudgets.text(bucket.trialBudgets)
        return "\(rules); \(bucket.randomised) randomised: no counterexample in \(budgets) trials"
    }

    static func removedSegment(_ removed: RemovedGuarantees) -> String? {
        guard !removed.isEmpty else {
            return nil
        }
        var named = removed.rules.map(\.rawValue)
        if removed.indeterminate > 0 {
            named.append("\(removed.indeterminate) indeterminate")
        }
        return "guarantees removed: \(removed.count) (\(named.joined(separator: ", ")))"
    }
}
