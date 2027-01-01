/// IN-2 in RP-1's provenance block: each revision's partition hashes beside its SHA, and each
/// arm's key under its status. Hashes are cut to ``ArmKey/shortLength`` digits; the JSON has them
/// whole.
enum ArmKeyLines {
    /// `    trees (IN-2): production <hash>, tests <hash>` for `revision`, read from the arms built
    /// from it; for the head, a partition equal to the base's says `(same as base)`. Nothing when
    /// no arm carries a key. The hashes are of the package's own files, so the lines say so when others changed
    /// (`outside`, E137).
    static func trees(_ revision: Revision, arms: [ArmResult], outside: Bool = false) -> [String] {
        guard let production = hash(.production, of: revision, arms: arms),
              let test = hash(.test, of: revision, arms: arms) else {
            return []
        }
        func label(_ partition: TreePartition, _ value: String) -> String {
            let same = revision == .head && hash(partition, of: .base, arms: arms) == value
            return ArmKey.short(value) + (same ? " (same as base\(outside ? " in this package" : ""))" : "")
        }
        return ["    trees (IN-2): production \(label(.production, production)), tests \(label(.test, test))"]
    }

    /// `    key (IN-2): <hash>`, naming the first earlier arm with the same key (same trees,
    /// fingerprint and tool: CM-18's R01 = R00 when the test tree is unchanged).
    static func key(of arm: ArmResult, among arms: [ArmResult], outside: Bool = false) -> [String] {
        guard let key = arm.key else {
            return []
        }
        let twin = arms.first { $0.arm < arm.arm && $0.key?.key == key.key }
        let trees = outside ? "same trees in this package" : "same trees"
        let same = twin.map { " (same as \($0.arm.rawValue): \(trees), fingerprint and tool)" } ?? ""
        return ["    key (IN-2): \(ArmKey.short(key.key))\(same)"]
    }

    /// `revision`'s hash of `partition`, from the first arm that takes that partition from it.
    static func hash(_ partition: TreePartition, of revision: Revision, arms: [ArmResult]) -> String? {
        arms.lazy.compactMap { arm -> String? in
            guard let key = arm.key else { return nil }
            switch partition {
            case .production:
                return arm.arm.production == revision ? key.production : nil

            case .test:
                return arm.arm.tests == revision ? key.test : nil
            }
        }.first
    }
}
