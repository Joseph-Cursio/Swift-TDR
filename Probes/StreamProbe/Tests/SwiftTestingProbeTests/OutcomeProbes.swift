import ProbeLib
import Testing

/// One test per outcome shape SW-1 / SW-1a map. The expected outcome is in each display name.
@Suite("Outcome probes")
struct OutcomeProbes {
    @Test("PASS") func passes() {
        #expect(ProbeLib.double(2) == 4)
    }

    @Test("FAIL at an assertion") func failsAtExpect() {
        #expect(ProbeLib.double(2) == 5)
    }

    @Test("FAIL at a require") func failsAtRequire() throws {
        let value: Int? = nil
        _ = try #require(value)
    }

    @Test("FAIL twice, two issues") func failsTwice() {
        #expect(ProbeLib.double(1) == 3)
        #expect(ProbeLib.double(2) == 5)
    }

    @Test("FAIL via Issue.record") func recordsIssue() {
        Issue.record("recorded by the probe")
    }

    @Test("ERROR: uncaught throw") func throwsError() throws {
        _ = try ProbeLib.failing()
    }

    @Test("FAIL: an error passed to Issue.record") func recordsError() {
        Issue.record(ProbeLib.ProbeError())
    }

    @Test("SKIPPED: disabled", .disabled("probe")) func disabled() {}

    @Test("SKIPPED: condition false", .enabled(if: false)) func conditionFalse() {}

    @Test("XFAIL: known issue recorded") func knownIssueRecorded() {
        withKnownIssue {
            #expect(ProbeLib.double(2) == 5)
        }
    }

    @Test("XFAIL: known throw") func knownIssueThrown() {
        withKnownIssue {
            _ = try ProbeLib.failing()
        }
    }

    @Test("XPASS: known issue not recorded") func knownIssueNotRecorded() {
        withKnownIssue {
            #expect(ProbeLib.double(2) == 4)
        }
    }

    @Test("PASS: intermittent known issue not recorded") func intermittentNotRecorded() {
        withKnownIssue(isIntermittent: true) {
            #expect(ProbeLib.double(2) == 4)
        }
    }

    @Test("XFAIL: intermittent known issue recorded") func intermittentRecorded() {
        withKnownIssue(isIntermittent: true) {
            #expect(ProbeLib.double(2) == 5)
        }
    }

    @Test("PASS: warning issue only") func warningOnly() {
        Issue.record("warning from the probe", severity: .warning)
    }

    @Test("Parameterised: one case fails", arguments: [1, 2, 3])
    func parameterised(value: Int) {
        #expect(ProbeLib.double(value) != 4)
    }

    @Test("Parameterised: all pass", arguments: [1, 2])
    func parameterisedPass(value: Int) {
        #expect(ProbeLib.double(value) > 0)
    }
}

/// A suite whose `init` fails: setup failure (NO-3).
@Suite("Setup probes")
struct SetupProbes {
    let value: Int

    init() throws {
        value = try ProbeLib.failing()
    }

    @Test("ERROR in setup (suite init throws)") func afterFailingInit() {
        #expect(value == 0)
    }
}

/// Nested suites, to see the runner ID's type path.
@Suite("Outer")
struct Outer {
    @Suite("Inner")
    struct Inner {
        @Test("PASS nested") func nested() {}
    }
}

@Test("PASS: free function") func freeFunction() {
    #expect(true)
}

/// A suite whose `init` records an issue instead of throwing (NO-3: a failure in setup).
@Suite("Setup issue probes")
struct SetupIssueProbes {
    init() {
        Issue.record("recorded in the suite init")
    }

    @Test("FAIL in setup (suite init records an issue)") func afterRecordingInit() {
        #expect(ProbeLib.double(1) == 2)
    }
}

/// A disabled suite: does the stream skip the suite, its tests, or both?
@Suite("Disabled suite", .disabled("probe suite"))
struct DisabledSuite {
    @Test("SKIPPED: in a disabled suite") func insideDisabledSuite() {}
}

/// A failure recorded by a helper in another declaration (NO-3: outside the body).
enum ProbeHelpers {
    static func check(_ value: Int) {
        #expect(value == 5)
    }
}

@Suite("Helper probes")
struct HelperProbes {
    @Test("FAIL outside the body (in a helper)") func failsInHelper() {
        ProbeHelpers.check(ProbeLib.double(2))
    }

    @Test("CANCELLED: Test.cancel (SW-1b)") func cancels() throws {
        try Test.cancel("probe cancel")
    }
}

/// A suite trait whose scope cancels the suite before its tests start (SW-1b, E7).
struct CancellingScope: SuiteTrait, TestScoping {
    func provideScope(for test: Test, testCase: Test.Case?, performing function: () async throws -> Void) async throws {
        try Test.cancel("suite scope cancels")
    }
}

/// A suite trait whose scope records an issue and then runs the tests (E7).
struct RecordingScope: SuiteTrait, TestScoping {
    func provideScope(for test: Test, testCase: Test.Case?, performing function: () async throws -> Void) async throws {
        Issue.record("recorded by the suite scope")
        try await function()
    }
}

@Suite("Cancelled suite", CancellingScope())
struct CancelledSuite {
    @Test("CANCELLED: in a suite its scope cancelled") func insideCancelledSuite() {}
}

@Suite("Scope issue suite", RecordingScope())
struct ScopeIssueSuite {
    @Test("FAIL in setup (a suite scope recorded an issue)") func afterScopeIssue() {}
}

/// A condition that throws: the test never starts (E2).
func throwingCondition() throws -> Bool { throw ProbeLib.ProbeError() }

@Suite("More outcome probes")
struct MoreOutcomeProbes {
    @Test("CANCELLED: one case cancelled (testCaseCancelled)", arguments: [1, 2, 3])
    func cancelsOneCase(value: Int) throws {
        if value == 2 { try Test.cancel("probe case cancel") }
    }

    @Test("ERROR: .enabled(if:) condition throws", .enabled(if: try throwingCondition()))
    func conditionThrows() {}
}

@Test func `PASS: a raw identifier / with a slash and v1.2`() {}

@Suite struct `Raw.Suite` {
    @Test func `PASS in a raw-named suite`() {}
}
