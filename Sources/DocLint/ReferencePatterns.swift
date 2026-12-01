import Foundation

/// The regular expressions `ReferenceScanner` reads with.
///
/// The parts of a range or list are joined by a gap: whitespace that may wrap to the next line
/// of a comment or quote (`///`, `//`, `>`), so `IN-1–3,` then `/// 6.` is one list.
enum ReferencePatterns {
    // MARK: - Pieces

    /// No identifier character follows.
    static let boundary = "(?![A-Za-z0-9_])"
    /// Optional whitespace, wrapping across comment or quote markers.
    static let gap = #"(?:\s*\n[ \t]*(?:/{2,}+|>))*\s*"#
    /// At least one whitespace character, wrapping the same way.
    static let space = #"(?=\s)"# + gap
    /// What must follow a bare number that inherits its prefix after `,`, `and`, `or`, `to` or a
    /// hyphen: punctuation (a string literal's backslash and a dash with space around it included)
    /// or a line end, so `SW-23, 2,000 tests` names SW-23 alone and `EX-5, 2–3 runs` EX-5 alone.
    static let listEndText = #"(?=\s*(?:$|[;:)\]|<(/"*`\\]|(?<=\s)[—–](?=\s)|,(?!\d)|\.(?!\d)|(?:and|or)\b|['’]s\b))"#
    /// A number path (`12.6`, `A.1`) that no letter, digit or further `.n` follows (`§4b` is
    /// another document's).
    static let path = #"(\d+(?:\.\d+)*|[A-Z](?:\.\d+)*)(?![A-Za-z0-9_]|\.\d)"#
    /// A number-only path, for the bare items of a single-`§` list.
    static let numericPath = #"(\d+(?:\.\d+)*)(?![A-Za-z0-9_]|\.\d)"#
    /// `,` (optionally `, and` / `, or`) or ` and ` / ` or ` between list items.
    static let listSeparator = #"(?:"# + gap + "," + gap + "(?:(?:and|or)" + space + ")?|"
        + space + "(?:and|or)" + space + ")"
    /// An en or em dash between two ends.
    static let dash = gap + "[–—]" + gap

    // MARK: - Requirements

    /// A known prefix, a number and an optional suffix letter. An uppercase suffix is
    /// read, so it is reported as the unknown ID it is.
    static let requirementToken = DefinitionParser.regex(
        #"(?<![A-Za-z0-9_])(\#(RequirementFamilies.alternation))-(\d+)([a-zA-Z]?)"# + boundary
    )
    /// `UC-5a–d`.
    static let requirementSuffixRange = DefinitionParser.regex("[–—]([a-z])" + boundary)
    /// The end of a range: a dash, a tight hyphen, a spaced hyphen, `to` or `through`, and an
    /// optional repeated prefix. `RangeSeparator` decides whether a bare end counts.
    static let requirementRange = DefinitionParser.regex(
        "(" + dash + #"|-(?=(?:[A-Z]+-)?\d)|"# + space + "(?:to|through|-)" + space + ")"
            + #"(?:([A-Z]+)-)?(\d+)([a-z]?)"# + boundary
    )
    /// A list item after `,`, `and` or `or`: it must end at punctuation or a line end.
    static let requirementCommaItem = DefinitionParser.regex(
        listSeparator + #"(\d+)([a-z]?)(?:"# + dash + #"(\d+)([a-z]?))?"# + listEndText,
        options: .anchorsMatchLines
    )
    /// A list item after `/`: counts are never written after a slash, so a word may follow
    /// (`the VA-7/8/9 profiles`).
    static let requirementSlashItem = DefinitionParser.regex(
        gap + "/" + gap + #"(\d+)([a-z]?)(?:"# + dash + #"(\d+)([a-z]?))?"# + boundary
    )

    // MARK: - Decisions

    /// `D<n>` / `E<n>` standing alone, or after a hyphen that follows a lowercase word (`per-E62`;
    /// `R-E4` is not one).
    static let decisionToken = DefinitionParser.regex(
        #"(?:(?<=[a-z]-)|(?<![A-Za-z0-9_\-{#+\\]))([DE])(\d+)"# + boundary
    )
    /// The end of a decision range, with an optional repeated letter.
    static let decisionRange = DefinitionParser.regex(
        "(" + dash + #"|-(?=[DE]?\d)|"# + space + "(?:to|through|-)" + space + #")([DE])?(\d+)"# + boundary
    )
    /// A bare decision number after `,`, `and` or `or` (`D1, 2`).
    static let decisionCommaItem = DefinitionParser.regex(
        listSeparator + #"(\d+)(?:"# + dash + #"(\d+))?"# + listEndText,
        options: .anchorsMatchLines
    )
    /// A bare decision number after `/`.
    static let decisionSlashItem = DefinitionParser.regex(
        gap + "/" + gap + #"(\d+)(?:"# + dash + #"(\d+))?"# + boundary
    )

    // MARK: - Sections

    /// `§` or `§§`, an optional space, and a path.
    static let sectionToken = DefinitionParser.regex(#"(§§?)[  ]?"# + path)
    /// `Appendix A`, `Appendix A.1`: the PRD's appendix written out in words.
    static let appendixToken = DefinitionParser.regex(
        #"(?<![A-Za-z0-9_])(Appendix[  ]+)([A-Z](?:\.\d+)*)(?![A-Za-z0-9_]|\.\d)"#
    )
    /// The end of a section range after a dash or a tight hyphen; group 1 is the `§` when repeated.
    static let sectionRange = DefinitionParser.regex("(?:" + dash + #"|-(?=§|\d))(§?)"# + path)
    /// A `§§` list item (`§§1–11 and 13–17`).
    static let sectionListItem = DefinitionParser.regex(
        #"(?:\s*,\s*(?:and\s+)?|\s+and\s+)"# + path + "(?:" + dash + path + ")?"
    )
    /// A single-`§` list item (`§7.6, 7.8`): a number path that ends at punctuation or a line end.
    static let sectionBareListItem = DefinitionParser.regex(
        listSeparator + numericPath + "(?:" + dash + numericPath + ")?" + listEndText,
        options: .anchorsMatchLines
    )

    // MARK: - Lists

    /// Whether a bare number ends at punctuation or a line end.
    static let listEnd = DefinitionParser.regex(listEndText, options: .anchorsMatchLines)
    /// A parenthetical without digits or `§` between list items (`CF-1 (core), 2`): it names no
    /// reference, so the list may continue past it.
    static let parenthetical = DefinitionParser.regex(#"\s*\([^()\n\d§]*\)"#)
}
