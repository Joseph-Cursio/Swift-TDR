/// The spelling of one context member (SW-14), shared by the profile that lists them on
/// an ``InventoryEntry`` and by the core that matches a changed ``SupportItem`` or resource
/// against them under `--support-scope callgraph` (CL-2). Language-neutral: a member is a
/// declaration of the test's suite or one its call graph reaches, a suite attribute list,
/// a trait, a resource named by literal, or ``anyResource``.
public enum ContextMember {
    /// A named support declaration: `decl:<Suite.Path>.<name>`, or `decl:<name>` at file scope.
    public static func declaration(suitePath: [String], name: String) -> String {
        "decl:" + (suitePath + [name]).joined(separator: ".")
    }

    /// The attribute list (and inheritance clause) of the suite at `suitePath`: `attributes:<Suite.Path>`.
    public static func attributes(suitePath: [String]) -> String {
        "attributes:" + suitePath.joined(separator: ".")
    }

    /// One of the test's own traits, as display text: `trait:<text>`.
    public static func trait(_ text: String) -> String {
        "trait:" + text
    }

    /// A resource named by a string literal (with its extension when one was given): `resource:<name>`.
    public static func resource(_ literal: String) -> String {
        resourcePrefix + literal
    }

    /// CL-2, SW-14 (E79): a resource read whose name is not a literal (a `forResource:` argument
    /// that is a parameter, an interpolation or `nil`, or a read of the whole resource bundle). It
    /// may read any resource, so it reaches every changed resource of its module.
    public static let anyResource = resource("*")

    /// The members a support item answers to (CL-2): its attribute member, or one declaration
    /// member per declared name. Empty when the item declares no name (top-level code, a macro
    /// expansion), so no member can name it and it keeps marking the whole target.
    public static func members(of item: SupportItem) -> Set<String> {
        switch item.kind {
        case .suiteAttributes:
            [attributes(suitePath: item.suitePath)]

        case .declaration:
            Set(item.names.map { declaration(suitePath: item.suitePath, name: $0) })
        }
    }

    /// Whether `member` is a `resource:` member.
    public static func isResource(_ member: String) -> Bool {
        member.hasPrefix(resourcePrefix)
    }

    /// CL-2, SW-14: whether a `resource:` member names the file at `path` by literal. The
    /// literal's last path component must equal the file name, or its stem when the literal has
    /// no extension. ``anyResource`` names no file.
    public static func resourceMember(_ member: String, names path: String) -> Bool {
        guard isResource(member), member != anyResource else { return false }
        let literal = lastComponent(String(member.dropFirst(resourcePrefix.count)))
        let fileName = lastComponent(path)
        guard !literal.isEmpty else { return false }
        if fileName == literal { return true }
        guard !literal.contains("."), let dot = fileName.lastIndex(of: ".") else { return false }
        return fileName[..<dot] == literal
    }

    /// CL-2, SW-14 (E79): whether a row with `member` may read the file at `path`: the member
    /// names it by literal, or it is ``anyResource``.
    public static func resourceMember(_ member: String, mayRead path: String) -> Bool {
        member == anyResource || resourceMember(member, names: path)
    }

    private static let resourcePrefix = "resource:"

    private static func lastComponent(_ path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }
}
