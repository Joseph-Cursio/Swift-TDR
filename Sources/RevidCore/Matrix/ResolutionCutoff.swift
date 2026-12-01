import Foundation

/// EX-10, SW-9: the date a revision with no committed lock file resolves its dependencies
/// under: each one takes the newest version its manifest allows that was tagged on or before
/// this day (UTC). The PR's merge date in the evaluation corpus, for both revisions; the run
/// date on a live PR.
public struct ResolutionCutoff: Hashable, Sendable, Codable, CustomStringConvertible {
    /// The day as `YYYY-MM-DD`.
    public let day: String
    /// The last second of the day, UTC, in seconds since 1970: a tag dated at or before it counts.
    public let endOfDay: Int

    /// The cutoff for `text`, a real calendar day written `YYYY-MM-DD`; `nil` otherwise.
    public init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              text.allSatisfy({ $0 == "-" || $0.isASCII && $0.isNumber }),
              let year = Int(parts[0]), let month = Int(parts[1]), let dayOfMonth = Int(parts[2])
        else {
            return nil
        }
        let utc = Self.calendar
        let components = DateComponents(year: year, month: month, day: dayOfMonth)
        guard let start = utc.date(from: components),
              utc.dateComponents([.year, .month, .day], from: start) == components
        else {
            return nil
        }
        day = text
        endOfDay = Int(start.timeIntervalSince1970) + 86_399
    }

    /// The run date: the UTC day of `now`.
    public static func runDate(_ now: Date = Date()) -> Self {
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        let text = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 1, parts.day ?? 1)
        let start = Int(calendar.startOfDay(for: now).timeIntervalSince1970)
        return Self(day: text, endOfDay: start + 86_399)
    }

    private init(day: String, endOfDay: Int) {
        self.day = day
        self.endOfDay = endOfDay
    }

    public var description: String { day }

    /// The end of the day as git's `--before` reads it.
    public var gitDate: String { "\(day) 23:59:59 +0000" }

    private static var calendar: Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return gregorian
    }
}
