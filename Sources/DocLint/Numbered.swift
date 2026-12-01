/// The number and optional suffix letter of a requirement ID (`16` and `a` in `SW-16a`).
struct Numbered: Hashable {
    /// The number.
    let number: Int
    /// The suffix letter (uppercase only as written in a typo), or empty.
    let suffix: String
}
