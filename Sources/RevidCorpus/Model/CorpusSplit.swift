/// §13.3: the split a repository belongs to. Tuning repositories may be read at will; evaluation
/// repositories feed the evaluation draws, which are disjoint from tuning by repository.
public enum CorpusSplit: String, Codable, CaseIterable, Hashable, Sendable {
    /// The tuning split.
    case tuning
    /// The evaluation split.
    case evaluation
}
