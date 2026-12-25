import RevidCore

/// D9 (#48): what a test of one target may use from outside the target's own Swift files: its resources, and the
/// test-support targets it depends on (SW-10). Read only for a target that a test moved into or out of
/// (``TargetMoves``), so it is empty for any other.
struct TargetSurroundings {
    /// The resources a literal can name, by file name and by the name without its extension
    /// (``ContextMember/resourceMember(_:names:)``).
    private var resources: [String: [ReachedSupport]] = [:]
    var support: [LexicalReach] = []

    init() {
        // Nothing to read.
    }

    /// `resources` are the target's, one for each file name.
    init(resources: [ReachedSupport], support: [LexicalReach]) {
        for resource in resources {
            let name = Self.fileName(resource.file)
            self.resources[name, default: []].append(resource)
            guard let dot = name.lastIndex(of: "."), !name[..<dot].contains(".") else { continue }
            self.resources[String(name[..<dot]), default: []].append(resource)
        }
        self.support = support
    }

    var hasResources: Bool { !resources.isEmpty }

    /// The resources that the literals in `names` (``ContextReferences/resources``) name.
    func resources(named names: Set<String>) -> Set<ReachedSupport> {
        Set(names.flatMap { resources[Self.fileName($0)] ?? [] })
    }

    static func fileName(_ path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }
}
