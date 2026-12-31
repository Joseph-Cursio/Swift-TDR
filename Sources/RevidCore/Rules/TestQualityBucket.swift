/// TQ-1's buckets over new and modified tests, in TQ-1's order.
public enum TestQualityBucket: String, CaseIterable, Hashable, Sendable, Codable {
    /// N1, N6, M3, M5, M10.
    case discriminate
    /// N3, M1, M2, M2s.
    case passOnBoth = "pass-on-both"
    /// N2, M11, N1i.
    case noBeforeEvidence = "no-before-evidence"
    /// N4, N5, N7, M9.
    case redOrSilencedAtHead = "red-or-silenced-at-head"
    /// M4.
    case loosenedToPass = "loosened-to-pass"
    /// M6, M7.
    case editedWhileRed = "edited-while-red"
    /// M8, and rows no bucketed rule matches (gated, H1, B1, Z1).
    case indeterminate

    /// The rules of the bucket, in TQ-1's list order.
    public var rules: [RuleID] {
        switch self {
        case .discriminate: [.n01, .n06, .m03, .m05, .m10]
        case .passOnBoth: [.n03, .m01, .m02, .m2s]
        case .noBeforeEvidence: [.n02, .m11, .n1i]
        case .redOrSilencedAtHead: [.n04, .n05, .n07, .m09]
        case .loosenedToPass: [.m04]
        case .editedWhileRed: [.m06, .m07]
        case .indeterminate: [.m08]
        }
    }

    /// The block's phrase (Appendix A.1's wording).
    public var phrase: String {
        switch self {
        case .discriminate: "discriminate"
        case .passOnBoth: "pass on old code too"
        case .noBeforeEvidence: "no before-evidence"
        case .redOrSilencedAtHead: "red or silenced at head"
        case .loosenedToPass: "loosened to pass"
        case .editedWhileRed: "edited while red on base"
        case .indeterminate: "indeterminate"
        }
    }
}
