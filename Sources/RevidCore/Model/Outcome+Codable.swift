/// The JSON form of an ``Outcome``: `{"kind": "FAIL", "site": "assertion"}`, with `raw`
/// (INFRA, NO-1), `reason` (HARNESS-INCOMPATIBLE) or `failures` / `runs` (FLAKY) where the
/// outcome carries them. Kinds are the §6.5 names.
extension Outcome: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, site, raw, reason, failures, runs
    }

    /// The §6.5 name of each payload-free outcome, and of each outcome kind.
    private static let simpleKinds: [String: Self] = [
        "PASS": .pass, "XPASS": .xpass, "ERROR": .error, "CRASH": .crash, "TIMEOUT": .timeout,
        "SKIPPED": .skipped, "XFAIL": .xfail, "DNC(unit)": .dncUnit, "DNC(collateral)": .dncCollateral,
        "DNC(target)": .dncTarget, "NOT-RUN": .notRun, "UNATTRIBUTED": .unattributed,
        "CANCELLED": .cancelled, "UNCONFIRMED": .unconfirmed, "ABSENT": .absent, "NOT-MEANINGFUL": .notMeaningful,
    ]

    /// Every `kind` JSON can hold, one per case, for RP-5's schema (E53).
    public static let kinds = [
        "PASS", "XPASS", "FAIL", "ERROR", "CRASH", "TIMEOUT", "SKIPPED", "XFAIL", "DNC(unit)", "DNC(collateral)",
        "DNC(target)", "HARNESS-INCOMPATIBLE", "NOT-RUN", "UNATTRIBUTED", "CANCELLED", "INFRA", "FLAKY",
        "UNCONFIRMED", "ABSENT", "NOT-MEANINGFUL",
    ]

    /// The `kind` written to JSON.
    public var kind: String {
        switch self {
        case .fail: "FAIL"
        case .harnessIncompatible: "HARNESS-INCOMPATIBLE"
        case .infra: "INFRA"
        case .flaky: "FLAKY"
        case .absent: "ABSENT"
        case .notMeaningful: "NOT-MEANINGFUL"
        default: label
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name = try container.decode(String.self, forKey: .kind)
        switch name {
        case "FAIL":
            self = .fail(site: try container.decode(FailureSite.self, forKey: .site))

        case "HARNESS-INCOMPATIBLE":
            self = .harnessIncompatible(reason: try container.decode(String.self, forKey: .reason))

        case "INFRA":
            self = .infra(raw: try container.decodeIfPresent(String.self, forKey: .raw))

        case "FLAKY":
            self = .flaky(
                failures: try container.decode(Int.self, forKey: .failures),
                runs: try container.decode(Int.self, forKey: .runs)
            )

        default:
            guard let simple = Self.simpleKinds[name] else {
                throw DecodingError.dataCorruptedError(
                    forKey: .kind, in: container, debugDescription: "unknown outcome kind \(name)"
                )
            }
            self = simple
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        switch self {
        case .fail(let site):
            try container.encode(site, forKey: .site)

        case .harnessIncompatible(let reason):
            try container.encode(reason, forKey: .reason)

        case .infra(let raw):
            try container.encodeIfPresent(raw, forKey: .raw)

        case let .flaky(failures, runs):
            try container.encode(failures, forKey: .failures)
            try container.encode(runs, forKey: .runs)

        default:
            break
        }
    }
}
