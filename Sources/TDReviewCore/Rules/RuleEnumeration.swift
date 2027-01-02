import Foundation
import Synchronization

/// FI-5 (E50): enumerates every class × every combination of outcomes in the cells it reads,
/// crossed with tiers, capability profiles, B1 and the facts each class reads, and checks the
/// table's invariants on every combination. Settings run concurrently; their results merge in
/// setting order, so the report is the same on every run (NFR-1).
public enum RuleEnumeration {
    /// Rules that read the same cells with disjoint patterns: never two on one row.
    static let partitions: [Set<RuleID>] = [
        [.x01, .x1r, .x06], [.x02, .x06], [.x03, .x06], [.x04, .x06], [.x05, .x06],
        [.m01, .m02, .m2s], [.n01, .n1i, .n02, .n03, .n06, .n07], [.s01, .s02, .s03, .s05, .s06],
        [.u01, .u02, .u03, .u04, .u05, .u06, .u08, .u09, .u10],
    ]

    /// FI-5: enumerates every setting against `table` and merges the results in setting order.
    public static func run(table: RuleTable) -> EnumerationReport {
        let settings = EnumerationSetting.all
        let results = Mutex<[Int: EnumerationCollector]>([:])
        DispatchQueue.concurrentPerform(iterations: settings.count) { index in
            let collector = collect(settings[index], table: table)
            results.withLock { $0[index] = collector }
        }
        let partials = results.withLock { $0 }
        var merged = EnumerationCollector(table: table)
        for index in settings.indices {
            if let partial = partials[index] {
                merged.merge(partial)
            }
        }
        return merged.report
    }

    static func collect(_ setting: EnumerationSetting, table: RuleTable) -> EnumerationCollector {
        var collector = EnumerationCollector(table: table)
        let judge = RowJudge(table: table, context: setting.context)
        let crossFacts = EnumerationSpace.crossFacts(setting.variant.changeClass)
        for tuple in setting.tuples {
            let row = setting.row(tuple)
            for (index, cross) in crossFacts.enumerated() {
                let verdict = judge.verdict(row, cross: cross)
                collector.record(verdict, row: row, setting: setting, tuple: tuple, reference: index == 0)
            }
        }
        return collector
    }
}
