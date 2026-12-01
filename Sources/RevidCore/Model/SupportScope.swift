/// How far a support change reaches (CL-2): every test of the dependent test targets
/// (`target`, the default over-approximation), or only the tests whose context members
/// (SW-14) name the changed item (`callgraph`, opt-in and labelled `narrowed`).
public enum SupportScope: String, CaseIterable, Hashable, Sendable, Codable {
    case target
    case callgraph
}
