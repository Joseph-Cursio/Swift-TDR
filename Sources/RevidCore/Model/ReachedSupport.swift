/// D9 (#42): one support declaration a test reaches, resolved from where the test is declared. The profile lists them
/// on an ``InventoryEntry``; ``SupportReachChange`` compares a matched test's two lists. Where the declaration sits is
/// left out of the comparison, so ``file`` only says where to look.
public struct ReachedSupport: Hashable, Sendable, Codable {
    /// How sure it is that the test uses it, and as what (#48).
    public enum Kind: Hashable, Sendable, Codable {
        /// A function of the test's own scopes, called by its name alone, by the test or by what it reaches, in a call
        /// that no other declaration fits (E106).
        case helper
        /// Any other declaration the test's names resolve to.
        case declaration
        /// A member of a type the target doesn't declare (`Int.isTen`), reached by the member's name: the value may be
        /// of another type.
        case member(String)
        /// What a name that the target doesn't declare reaches in a test-support target it imports (SW-10), a
        /// function's with its labels and types. Where only one side has it, a library's declaration of that name may
        /// be the one used.
        case imported(String)
        /// A resource of the target, by its file name.
        case resource(String)
    }

    public var kind: Kind
    public var file: String
    /// The declaration's normalised text, as ``SupportItem/text``; a resource's content hash.
    public var text: String

    public init(file: String, text: String, kind: Kind = .declaration) {
        self.kind = kind
        self.file = file
        self.text = text
    }

    /// Whether the test's names say for certain that it uses this. Anything else counts only beside one of the same
    /// name on the other side.
    var isCertain: Bool {
        switch kind {
        case .helper, .declaration: true
        case .imported, .member, .resource: false
        }
    }
}
