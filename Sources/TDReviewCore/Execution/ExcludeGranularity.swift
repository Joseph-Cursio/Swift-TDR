/// The smallest load unit a profile can exclude from a build (§6.5, §11.2).
public enum ExcludeGranularity: String, Hashable, Sendable, Codable {
    case test, file, module, target
}
