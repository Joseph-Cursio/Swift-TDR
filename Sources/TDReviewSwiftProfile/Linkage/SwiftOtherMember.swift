/// E123: a property, enum case or type that a type or file declares, as ``SwiftCalledTests`` looks it up. One nearer to
/// a call hides a function of its name further out.
struct SwiftOtherMember: Hashable, Sendable {
    var name: String
    /// The types it is declared in.
    var scope: SwiftLexicalScope
    /// ``SwiftLexicalScope/isFilePrivate(_:)``.
    var isFilePrivate: Bool
}
