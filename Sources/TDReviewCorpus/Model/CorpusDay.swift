import Foundation

/// A UTC calendar day, written `YYYY-MM-DD`: the frame's `as_of`, the window's ends and a pull
/// request's merge day (EX-10's resolution cutoff). Day arithmetic is integer arithmetic on the
/// proleptic Gregorian calendar, so no clock, calendar or time zone setting is read (NFR-1).
public struct CorpusDay: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    /// A civil date's parts.
    private struct Civil {
        var year: Int
        var month: Int
        var day: Int
    }

    private static let secondsPerDay = 86_400.0

    /// Days since 1970-01-01.
    public let daysSinceEpoch: Int

    /// `YYYY-MM-DD`.
    public var description: String {
        let civil = Self.civil(fromDays: daysSinceEpoch)
        let year = String(civil.year)
        let paddedYear = String(repeating: "0", count: max(0, 4 - year.count)) + year
        return paddedYear + "-" + Self.twoDigits(civil.month) + "-" + Self.twoDigits(civil.day)
    }

    /// The day `daysSinceEpoch` days after 1970-01-01.
    public init(daysSinceEpoch: Int) {
        self.daysSinceEpoch = daysSinceEpoch
    }

    /// A day spelled exactly `YYYY-MM-DD`; anything else, or a date that does not exist, is nil.
    public init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else {
            return nil
        }
        let candidate = Self(daysSinceEpoch: Self.days(year: year, month: month, day: day))
        guard candidate.description == text else {
            return nil
        }
        self = candidate
    }

    /// The UTC day of an ISO 8601 timestamp such as GitHub's `mergedAt`; nil when it does not parse.
    public static func ofTimestamp(_ timestamp: String) -> Self? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        var date = formatter.date(from: timestamp)
        if date == nil {
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            date = formatter.date(from: timestamp)
        }
        guard let date else {
            return nil
        }
        return Self(daysSinceEpoch: Int((date.timeIntervalSince1970 / secondsPerDay).rounded(.down)))
    }

    /// Orders days in time.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.daysSinceEpoch < rhs.daysSinceEpoch
    }

    /// Reads `YYYY-MM-DD`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = Self(text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "not a YYYY-MM-DD day: \(text)")
        }
        self = day
    }

    /// The day `days` days later (earlier when negative).
    public func adding(days: Int) -> Self {
        Self(daysSinceEpoch: daysSinceEpoch + days)
    }

    /// Writes `YYYY-MM-DD`.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : String(value)
    }

    /// Days since 1970-01-01 of a civil date (H. Hinnant's `days_from_civil`).
    private static func days(year: Int, month: Int, day: Int) -> Int {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let shiftedMonth = (month + 9) % 12
        let dayOfYear = (153 * shiftedMonth + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// The civil date of a day count (H. Hinnant's `civil_from_days`).
    private static func civil(fromDays count: Int) -> Civil {
        let shifted = count + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        let year = yearOfEra + era * 400
        return Civil(year: month <= 2 ? year + 1 : year, month: month, day: day)
    }
}
