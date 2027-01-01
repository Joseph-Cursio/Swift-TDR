import Foundation
import TDReviewCore
import Testing

/// EX-10, SW-9: the resolution cutoff's day and its last second.
@Suite("Resolution cutoff dates (EX-10)")
struct ResolutionCutoffTests {
    @Test("A real day parses; its end is 23:59:59 UTC")
    func parsesDay() throws {
        let cutoff = try #require(ResolutionCutoff("2025-03-14"))
        #expect(cutoff.day == "2025-03-14")
        // 2025-03-14T23:59:59Z
        #expect(cutoff.endOfDay == 1_741_996_799)
        #expect(cutoff.gitDate == "2025-03-14 23:59:59 +0000")
    }

    @Test("Malformed or impossible days are refused", arguments: [
        "2025-3-14", "2025-02-30", "2025-13-01", "14-03-2025", "2025-03-14T00:00", "+025-03-14", "", "2025-03-1a",
    ])
    func refusesBadDays(text: String) {
        #expect(ResolutionCutoff(text) == nil)
    }

    @Test("The run date is the UTC day, whatever the local time zone")
    func runDateIsUTC() {
        // 2025-03-14T23:30:00Z is already 2025-03-15 east of UTC.
        let cutoff = ResolutionCutoff.runDate(Date(timeIntervalSince1970: 1_741_995_000))
        #expect(cutoff.day == "2025-03-14")
        #expect(cutoff.endOfDay == 1_741_996_799)
    }
}
