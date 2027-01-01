import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Silence markers (SW-15, D4, D5)")
struct SilenceMarkerExtractionTests {
    private func markers(_ source: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> [String] {
        try BodyFixture.entry(source, sourceLocation: sourceLocation).silenceMarkers
    }

    private func bodyMarkers(_ body: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> [String] {
        try BodyFixture.swiftTesting(body, sourceLocation: sourceLocation).silenceMarkers
    }

    @Test("An unmarked test has no markers")
    func none() throws {
        #expect(try bodyMarkers("#expect(x == 1)").isEmpty)
    }

    @Test(".disabled and .enabled(if:) traits are markers, and traits as display text (D7)")
    func conditionTraits() throws {
        let disabled = try BodyFixture.entry(#"@Test(.disabled("flaky"), .tags(.ledger)) func t() {}"#)
        #expect(disabled.silenceMarkers == ["disabled"])
        #expect(disabled.traits == [#".disabled("flaky")"#, ".tags(.ledger)"])

        #expect(try markers("@Test(.enabled(if: Env.ci)) func t() {}") == ["enabled-if"])
        #expect(try markers("@Test(.enabled { await probe() }) func t() {}") == ["enabled-if"])
        #expect(try markers("@Test(ConditionTrait.disabled()) func t() {}") == ["disabled"])
        #expect(try markers("@Test(.disabled(if: Env.ci)) func t() {}") == ["disabled"])
    }

    @Test("withKnownIssue, and isIntermittent: true as a second marker")
    func knownIssue() throws {
        #expect(try bodyMarkers("withKnownIssue { #expect(x == 1) }") == ["with-known-issue"])
        #expect(try bodyMarkers("withKnownIssue(\"bug\", isIntermittent: true) { #expect(x == 1) }") == [
            "with-known-issue", "with-known-issue-intermittent",
        ])
        #expect(try bodyMarkers("withKnownIssue(isIntermittent: false) { #expect(x == 1) }") == ["with-known-issue"])
    }

    @Test("XCTSkip, XCTSkipIf and XCTSkipUnless anywhere in the body; XCTExpectFailure")
    func xctestMarkers() throws {
        #expect(try BodyFixture.xctest(#"throw XCTSkip("later")"#).silenceMarkers == ["xctskip"])
        #expect(try BodyFixture.xctest("try XCTSkipIf(isCI)").silenceMarkers == ["xctskip"])
        #expect(try BodyFixture.xctest("if x { try XCTSkipUnless(ok) }").silenceMarkers == ["xctskip"])
        #expect(try BodyFixture.xctest(#"XCTExpectFailure("bug"); XCTAssertEqual(a, 1)"#).silenceMarkers == [
            "xctexpectfailure",
        ])
    }

    @Test("D5: a loop with an assertion and an early exit is a retry loop")
    func retryLoop() throws {
        #expect(try bodyMarkers("""
        for _ in 0..<3 {
            if (try? fetch()) == 200 { break }
        }
        """).isEmpty, "no assertion inside")
        #expect(try bodyMarkers("""
        for attempt in 0..<3 {
            if fetch() == 200 { #expect(attempt < 3); break }
        }
        """) == ["retry-loop"])
        #expect(try bodyMarkers("""
        while true {
            #expect(poll() != nil)
            if done { return }
        }
        """) == ["retry-loop"])
        #expect(try bodyMarkers("""
        repeat {
            guard poll() else { continue }
            #expect(state == .ready)
        } while retries > 0
        """) == ["retry-loop"])
    }

    @Test("D5: a plain loop over cases is not a retry loop")
    func plainCaseLoop() throws {
        #expect(try bodyMarkers("""
        for value in [1, 2, 3] {
            #expect(square(value) >= value)
        }
        """).isEmpty)
        // A `break` that leaves a `switch` and a `return` inside a closure do not leave the loop.
        #expect(try bodyMarkers("""
        for value in values {
            switch value {
            case 0: #expect(isZero(value))
            default: break
            }
            let doubled = values.map { return $0 * 2 }
            #expect(doubled.count == values.count)
        }
        """).isEmpty)
    }

    @Test("Suite .disabled / .enabled(if:) traits are inherited by every test in the suite, nested ones too")
    func suiteInherited() throws {
        let entries = BodyFixture.entries("""
        @Suite(.disabled("migrating")) struct LedgerTests {
            @Test func first() {}
            struct Nested {
                @Test(.enabled(if: Env.ci)) func second() {}
            }
        }
        @Suite(.serialized) struct OtherTests {
            @Test func third() {}
        }
        """)
        #expect(entries.map(\.silenceMarkers) == [["disabled"], ["disabled", "enabled-if"], []])
        // Suite traits are not the test's own traits (D7: suite traits are support, D9).
        #expect(entries.map(\.traits) == [[], [".enabled(if: Env.ci)"], []])
    }

    @Test("D4: attribute and suite markers count once; body markers once per occurrence; sorted")
    func dedupedAndSorted() throws {
        let entry = try BodyFixture.entry("""
        @Suite(.disabled()) struct S {
            @Test(.disabled(), .enabled(if: x)) func t() {
                withKnownIssue { #expect(a == 1) }
                withKnownIssue { #expect(b == 2) }
            }
        }
        """)
        #expect(entry.silenceMarkers == ["disabled", "enabled-if", "with-known-issue", "with-known-issue"])
    }
}
