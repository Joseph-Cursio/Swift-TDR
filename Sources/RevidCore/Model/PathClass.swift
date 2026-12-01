/// The class of a changed path (IN-6).
public enum PathClass: String, CaseIterable, Hashable, Sendable, Codable {
    case production
    case test
    case testSupport = "test-support"
    case resourceOrSnapshot = "resource/snapshot"
    case manifest
    case providerConfig = "provider config"
    /// Unclassified. Listed with a warning, never dropped (IN-6).
    case other
}
