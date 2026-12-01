/// A written range that names no IDs: it runs backwards or is implausibly long.
struct MalformedRange: Hashable {
    /// The range as written, whitespace collapsed.
    let written: String
    /// UTF-16 offset of the range in the file.
    let offset: Int
}
