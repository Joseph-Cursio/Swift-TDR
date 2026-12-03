/// One drawn pull request's line in `screen.json`: its status, the inferred merge method and
/// pairs, and for a screened one the ``ScreenFields``, written into the same object.
public struct ScreenEntry: Codable, Hashable, Sendable {
    /// `owner/name#N`.
    public var id: String
    /// The outcome.
    public var status: ScreenStatus
    /// Why it was not screened, or a note on the inference.
    public var detail: String?
    /// The inferred merge method, once the merge commit was found.
    public var mergeMethod: MergeMethod?
    /// The landed pair's base: the first parent, or `merge~c` for a verified rebase of c commits.
    public var landedBase: String?
    /// The landed pair's head: the merge commit.
    public var landedHead: String?
    /// The reviewed pair's head (the pull request's head commit), when its pull ref was fetched.
    public var reviewedHead: String?
    /// The reviewed pair's base: the merge base of the reviewed head and the landed base.
    public var reviewedBase: String?
    /// The static screen's values, when screened.
    public var screen: ScreenFields?

    private enum CodingKeys: String, CodingKey {
        case id, status, detail, mergeMethod, landedBase, landedHead, reviewedHead, reviewedBase
    }

    /// An entry of the given values.
    public init(
        id: String,
        status: ScreenStatus,
        detail: String? = nil,
        mergeMethod: MergeMethod? = nil,
        landedBase: String? = nil,
        landedHead: String? = nil,
        reviewedHead: String? = nil,
        reviewedBase: String? = nil,
        screen: ScreenFields? = nil
    ) {
        self.id = id
        self.status = status
        self.detail = detail
        self.mergeMethod = mergeMethod
        self.landedBase = landedBase
        self.landedHead = landedHead
        self.reviewedHead = reviewedHead
        self.reviewedBase = reviewedBase
        self.screen = screen
    }

    /// Decodes an entry; the screen fields are read from the same object when screened.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        status = try container.decode(ScreenStatus.self, forKey: .status)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
        mergeMethod = try container.decodeIfPresent(MergeMethod.self, forKey: .mergeMethod)
        landedBase = try container.decodeIfPresent(String.self, forKey: .landedBase)
        landedHead = try container.decodeIfPresent(String.self, forKey: .landedHead)
        reviewedHead = try container.decodeIfPresent(String.self, forKey: .reviewedHead)
        reviewedBase = try container.decodeIfPresent(String.self, forKey: .reviewedBase)
        screen = status == .screened ? try ScreenFields(from: decoder) : nil
    }

    /// Encodes the entry flat: its own keys and the screen fields in one object.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(status, forKey: .status)
        try container.encodeIfPresent(detail, forKey: .detail)
        try container.encodeIfPresent(mergeMethod, forKey: .mergeMethod)
        try container.encodeIfPresent(landedBase, forKey: .landedBase)
        try container.encodeIfPresent(landedHead, forKey: .landedHead)
        try container.encodeIfPresent(reviewedHead, forKey: .reviewedHead)
        try container.encodeIfPresent(reviewedBase, forKey: .reviewedBase)
        try screen?.encode(to: encoder)
    }
}
