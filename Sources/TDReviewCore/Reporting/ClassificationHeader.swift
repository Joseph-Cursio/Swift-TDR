/// The header of a `td-review classify` report (RP-1): which commits were compared, how each
/// was chosen (IN-1), which package, and the tool and profile versions.
public struct ClassificationHeader: Hashable, Sendable, Codable {
    /// Full SHA of the base commit.
    public var base: String
    /// How the base was chosen, e.g. `merge-base of HEAD and main` (IN-1).
    public var baseSelection: String
    /// Full SHA of the head commit.
    public var head: String
    /// How the head was chosen, e.g. `HEAD`.
    public var headSelection: String
    /// The package directory relative to the repository root; `.` for the root.
    public var packagePath: String
    /// The TD-Review version that wrote the report.
    public var toolVersion: String
    /// The language profile that read the package, e.g. `swift` (RP-1); absent when unknown.
    public var profile: String?
    /// That profile's version (RP-1); absent when unknown.
    public var profileVersion: String?

    /// A header from its parts.
    public init(
        base: String,
        baseSelection: String,
        head: String,
        headSelection: String,
        packagePath: String,
        toolVersion: String,
        profile: String? = nil,
        profileVersion: String? = nil
    ) {
        self.base = base
        self.baseSelection = baseSelection
        self.head = head
        self.headSelection = headSelection
        self.packagePath = packagePath
        self.toolVersion = toolVersion
        self.profile = profile
        self.profileVersion = profileVersion
    }

    /// A header for a resolved ``RevisionSelection``. An empty `packagePath` is written as `.`.
    public init(
        selection: RevisionSelection,
        packagePath: String,
        toolVersion: String,
        profile: String? = nil,
        profileVersion: String? = nil
    ) {
        self.init(
            base: selection.base,
            baseSelection: selection.baseSelection,
            head: selection.head,
            headSelection: selection.headSelection,
            packagePath: packagePath.isEmpty ? "." : packagePath,
            toolVersion: toolVersion,
            profile: profile,
            profileVersion: profileVersion
        )
    }

    /// RP-1: `td-review <toolVersion> · profile <profile> <profileVersion>`, leaving out what is unknown.
    public var versionLine: String {
        var line = "td-review \(toolVersion)"
        if let profile {
            line += " · profile \(profile)" + (profileVersion.map { " \($0)" } ?? "")
        } else if let profileVersion {
            line += " · profile \(profileVersion)"
        }
        return line
    }
}
