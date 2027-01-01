/// A GitHub repository's owner and name, as a package-list URL spells them (case kept).
public struct RepositoryCoordinates: Hashable, Sendable {
    /// The owner.
    public var owner: String
    /// The repository name, without `.git`.
    public var name: String

    /// `owner/name`.
    public var nameWithOwner: String { owner + "/" + name }

    /// Coordinates of `owner` and `name`.
    public init(owner: String, name: String) {
        self.owner = owner
        self.name = name
    }

    /// The coordinates of a `https://github.com/<owner>/<name>(.git)` URL, or nil for anything else.
    public init?(url: String) {
        let prefixes = ["https://github.com/", "http://github.com/", "https://www.github.com/"]
        guard let prefix = prefixes.first(where: { url.lowercased().hasPrefix($0) }) else {
            return nil
        }
        var path = String(url.dropFirst(prefix.count))
        while path.hasSuffix("/") {
            path.removeLast()
        }
        if path.lowercased().hasSuffix(".git") {
            path.removeLast(4)
        }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, let ownerPart = parts.first, let namePart = parts.last,
              !ownerPart.isEmpty, !namePart.isEmpty,
              !path.contains(where: { $0.isWhitespace || $0 == "?" || $0 == "#" }) else {
            return nil
        }
        self.init(owner: String(ownerPart), name: String(namePart))
    }
}
