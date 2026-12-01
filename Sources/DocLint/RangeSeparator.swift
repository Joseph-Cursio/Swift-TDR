/// How the two ends of a range are joined, which decides whether the end may drop its prefix.
///
/// A dash range may always drop it (`EX-1–6`, `E13–15`). A tight hyphen, `to` or `through` may drop
/// it only when the bare end stops at punctuation or a line end (`EX-1-9.`, `NFR-8 to 10;`), so
/// `SW-20 to 120 s` is no range. A spaced hyphen (`EX-1 - EX-12`) must repeat it.
enum RangeSeparator: Equatable {
    /// An en or em dash.
    case dash
    /// `-` with no space around it.
    case hyphen
    /// `-` with space around it.
    case spacedHyphen
    /// `to` or `through`.
    case word

    /// Classifies the separator text a range pattern matched (comment markers of a wrapped line
    /// included).
    init(_ written: String) {
        let core = written.filter { !$0.isWhitespace && $0 != "/" && $0 != ">" }
        switch core {
        case "–", "—":
            self = .dash

        case "-":
            self = written.contains(where: \.isWhitespace) ? .spacedHyphen : .hyphen

        default:
            self = .word
        }
    }

    /// Whether an end written without its prefix or letter makes a range here.
    func allowsBareEnd(endsList: Bool) -> Bool {
        switch self {
        case .dash: true
        case .hyphen, .word: endsList
        case .spacedHyphen: false
        }
    }
}
