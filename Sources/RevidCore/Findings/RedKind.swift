/// The kind of a red cell (E42): FAIL, ERROR, CRASH or TIMEOUT. A FAIL's site is not part of
/// the kind, so FAIL@A → FAIL(setup) is U4, not U5.
public enum RedKind: String, Hashable, Sendable, Codable {
    case fail, error, crash, timeout
}
