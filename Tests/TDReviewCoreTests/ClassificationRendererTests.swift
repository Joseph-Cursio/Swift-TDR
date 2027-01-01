import Foundation
import TDReviewCore
import Testing

/// The text header's version line, C-quoting of control characters and trial budgets
/// (findings 22, 30, 33).
@Suite("td-review classify report: version line, quoting and trial budgets (RP-1, D16)")
struct ClassificationRendererDetailTests {
    private static let versionedHeader = ClassificationHeader(
        base: String(repeating: "a", count: 40),
        baseSelection: "merge-base of HEAD and main",
        head: String(repeating: "b", count: 40),
        headSelection: "HEAD",
        packagePath: ".",
        toolVersion: "0.1.0-dev",
        profile: "swift",
        profileVersion: "0.2.0-test"
    )

    private static func row(_ name: String, reasons: [String] = [], causes: [SupportCause] = []) -> ClassifiedRow {
        let key = TestKey(module: "LibTests", suitePath: ["Props"], name: name)
        return ClassifiedRow(
            key: key,
            baseKey: key,
            headKey: key,
            changeClass: .supportAffected,
            framework: "swift-testing",
            file: "Tests/LibTests/LibTests.swift",
            reasons: reasons,
            match: TestMatch(method: .key, score: 1, threshold: 1),
            supportCauses: causes
        )
    }

    private static func lines(
        _ result: ClassificationResult,
        header: ClassificationHeader = versionedHeader
    ) -> [String] {
        ClassificationRenderer.text(result: result, header: header, all: true)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
    }

    @Test("RP-1: the text header names the tool and profile versions; unknown parts are left out (finding 33)")
    func versionLine() throws {
        let empty = ClassificationResult(rows: [], changedPaths: [], disclosures: [], warnings: [])
        #expect(Self.lines(empty).first == "td-review 0.1.0-dev · profile swift 0.2.0-test")
        var noProfile = Self.versionedHeader
        noProfile.profile = nil
        noProfile.profileVersion = nil
        #expect(noProfile.versionLine == "td-review 0.1.0-dev")
        let selection = RevisionSelection(base: "1", baseSelection: "given: v1", head: "2", headSelection: "HEAD")
        let selected = ClassificationHeader(selection: selection, packagePath: "", toolVersion: "1.0", profile: "swift")
        #expect(selected.versionLine == "td-review 1.0 · profile swift")

        let json = #"{"base": "a", "baseSelection": "b", "head": "c", "headSelection": "d", "packagePath": ".", "#
            + #""toolVersion": "1"}"#
        let decoded = try JSONDecoder().decode(ClassificationHeader.self, from: Data(json.utf8))
        #expect(decoded.profile == nil && decoded.profileVersion == nil)
    }

    @Test("Control characters in paths, keys, reasons and warnings are C-quoted, so each stays on one line (22)")
    func controlCharactersQuoted() {
        let newline = "Tests/LibTests/new\nline.json"
        let result = ClassificationResult(
            rows: [
                Self.row(
                    "tab\there()",
                    reasons: ["literal \"a\\b\" → \u{07}"],
                    causes: [SupportCause(kind: .resource, path: newline)]
                ),
            ],
            changedPaths: [
                ChangedPath(path: newline, change: .added, pathClass: .resourceOrSnapshot, module: "LibTests"),
                ChangedPath(path: "Tests/caf\u{E9}\u{7F}\u{85}.txt", change: .added, pathClass: .other, module: nil),
                ChangedPath(path: "Tests/plain \"quoted\".txt", change: .added, pathClass: .other, module: nil),
            ],
            disclosures: [],
            warnings: ["1 changed path(s) not classified (IN-6): a\r\nb"]
        )
        var oddHeader = Self.versionedHeader
        oddHeader.packagePath = "Pkg\u{2028}x"
        let lines = Self.lines(result, header: oddHeader)

        #expect(lines.contains("package: \"Pkg\\342\\200\\250x\""))
        #expect(lines.contains("warning: \"1 changed path(s) not classified (IN-6): a\\r\\nb\""))
        #expect(lines.contains("  resource/snapshot  added  \"Tests/LibTests/new\\nline.json\""))
        #expect(lines.contains("  other              added  \"Tests/caf\u{E9}\\177\\302\\205.txt\""))
        #expect(lines.contains("  other              added  \"Tests/plain \\\"quoted\\\".txt\"")) // D22 (revised)
        #expect(lines.contains("    resource  \"Tests/LibTests/new\\nline.json\""))
        #expect(lines.contains(
            "  support-affected  \"LibTests.Props/tab\\there()\"  "
                + "support: 1 cause listed under LibTests; "
                + "why: \"literal \\\"a\\\\b\\\" → \\a\""
        ))
        #expect(lines.count == 16)
    }

    @Test("N8, D22: a literal quote or backslash is quoted, and bidi controls are escaped as octal UTF-8")
    func quotesBackslashesAndBidi() {
        let paths = [#""a\nb.md""#, "a\nb.md", "docs/\u{202E}gnp.md", "d/\u{200F}x\u{2066}y\u{2069}.md", #"back\slash"#]
        let changed = paths.map { ChangedPath(path: $0, change: .added, pathClass: .other, module: nil) }
        let lines = Self.lines(ClassificationResult(rows: [], changedPaths: changed, disclosures: [], warnings: []))
        #expect(lines.filter { $0.hasPrefix("  other  added  ") }.map { $0.dropFirst(16) } == [
            #""\"a\\nb.md\"""#, #""a\nb.md""#, #""docs/\342\200\256gnp.md""#,
            #""d/\342\200\217x\342\201\246y\342\201\251.md""#, #""back\\slash""#,
        ])
    }

    @Test("D16: trial budgets show in row details when any is a literal; none when all are unknown (finding 30)")
    func trialBudgets() throws {
        var budgeted = Self.row("roundTrips()", reasons: ["literal input changed"])
        budgeted.trialBudgets = [100, nil, 500]
        var unknown = Self.row("other()")
        unknown.trialBudgets = [nil]
        let result = ClassificationResult(rows: [unknown, budgeted], changedPaths: [], disclosures: [], warnings: [])
        let lines = Self.lines(result)

        let line = try #require(lines.first { $0.contains("roundTrips()") })
        #expect(line.hasSuffix("why: literal input changed; trials: 100, not static, 500"))
        let other = try #require(lines.first { $0.contains("other()") })
        #expect(!other.contains("trials"))
    }
}

@Suite("td-review classify report: text and JSON (RP-9, NFR-1, FI-9)")
struct ClassificationRendererTests {
    private static let baseSHA = String(repeating: "a", count: 40)
    private static let headSHA = String(repeating: "b", count: 40)

    private static let header = ClassificationHeader(
        base: baseSHA,
        baseSelection: "merge-base of HEAD and main",
        head: headSHA,
        headSelection: "HEAD",
        packagePath: ".",
        toolVersion: "0.1.0-dev",
        profile: "swift",
        profileVersion: "0.2.0-test"
    )

    private static func key(_ suite: String, _ name: String, module: String = "LibTests") -> TestKey {
        TestKey(module: module, suitePath: [suite], name: name)
    }

    private static func split(_ target: TestKey) -> RowLink {
        RowLink(kind: .possibleSplit, target: target)
    }

    private static let byKey = TestMatch(method: .key, score: 1, threshold: 1)
    private static let byBody = TestMatch(method: .identicalBody, score: 1, threshold: 1)

    private static func row(
        _ key: TestKey,
        _ changeClass: ChangeClass,
        baseKey: TestKey? = nil,
        direction: AssertionDirection? = nil,
        reasons: [String] = [],
        match: TestMatch? = byKey,
        silenceMarkers: [String] = [],
        supportCauses: [SupportCause] = [],
        caseDelta: CaseDelta? = nil,
        links: [RowLink] = [],
        flags: Set<RowFlag> = []
    ) -> ClassifiedRow {
        let isNew = changeClass == .new
        let isDropped = changeClass == .dropped
        return ClassifiedRow(
            key: key,
            baseKey: isNew ? nil : (baseKey ?? key),
            headKey: isDropped ? nil : key,
            changeClass: changeClass,
            framework: "swift-testing",
            file: "Tests/LibTests/LibTests.swift",
            direction: direction,
            reasons: reasons,
            match: isNew || isDropped ? nil : match,
            silenceMarkers: silenceMarkers,
            supportCauses: supportCauses,
            caseDelta: caseDelta,
            links: links,
            flags: flags
        )
    }

    private static let partOne = key("Split", "partOne()")
    private static let partTwo = key("Split", "partTwo()")
    private static let both = key("Whole", "both()")
    private static let identityDisclosure =
        "identity: matched by key, then by identical body (renames and moves); similarity matching is not built"

    /// Matched rows of every body class, sorted by key.
    private static let matchedRows: [ClassifiedRow] = [
        row(key("LibTests", "addsNumbers()"), .modifiedAssertive, direction: .looser, reasons: ["operator == → <="]),
        row(key("LibTests", "formatsZero()"), .unchanged),
        row(
            key("LibTests", "parses(input:)"),
            .modifiedInput,
            reasons: ["arguments: changed"],
            caseDelta: .counted(added: 2, removed: 1),
            flags: [.configDependent]
        ),
        row(
            key("LibTests", "renamedTest()"),
            .supportAffected,
            baseKey: key("LibTests", "oldName()"),
            match: byBody,
            supportCauses: [
                SupportCause(kind: .manifest, path: "Package.swift"),
                SupportCause(kind: .helper, path: "Tests/LibTests/Helpers.swift"),
            ]
        ),
        row(key("LibTests", "skipsLater()"), .silenced, silenceMarkers: ["disabled", "with-known-issue"]),
        row(key("LibTests", "structural()"), .modifiedStructural),
        row(key("Moved", "same()"), .unchanged, baseKey: key("Old", "same()", module: "OtherTests"), match: byBody),
    ]

    /// An ambiguous identical-body group: one Dropped and two New rows linked as a possible split (D2).
    private static let splitRows: [ClassifiedRow] = [
        row(partOne, .new, links: [split(both)], flags: [.randomisedInputs, .configDependent]),
        row(partTwo, .new, links: [split(both)]),
        row(both, .dropped, links: [split(partTwo), split(partOne)]),
    ]

    private static let result = ClassificationResult(
        rows: matchedRows + splitRows,
        changedPaths: [
            ChangedPath(path: "Package.swift", change: .modified, pathClass: .manifest, module: nil),
            ChangedPath(
                path: "Tests/LibTests/Fixtures/input.json",
                change: .added,
                pathClass: .resourceOrSnapshot,
                module: "LibTests"
            ),
            ChangedPath(path: "Tests/LibTests/LibTests.swift", change: .modified, pathClass: .test, module: "LibTests"),
        ],
        disclosures: [identityDisclosure, "support-affected: target-level over-approximation (CL-2)"],
        warnings: ["unclassified paths (other): README.md"]
    )

    private static let testsLine = "Tests: 10 (2 unchanged · 1 support-affected · 1 modified-structural · "
        + "1 modified-assertive · 1 modified-input · 2 new · 1 dropped · 1 silenced)"

    private static let headerLines = [
        "td-review 0.1.0-dev · profile swift 0.2.0-test",
        "base: \(baseSHA) (merge-base of HEAD and main)",
        "head: \(headSHA) (HEAD)",
        "package: .",
        "· \(identityDisclosure)",
        "· support-affected: target-level over-approximation (CL-2)",
        "warning: unclassified paths (other): README.md",
        "",
        "Changed paths (3):",
        "  manifest           modified  Package.swift",
        "  resource/snapshot  added     Tests/LibTests/Fixtures/input.json",
        "  test               modified  Tests/LibTests/LibTests.swift",
        "",
        testsLine,
    ]

    /// D24: the rows that are listed one by one in either mode, by class: silenced, dropped,
    /// modified-assertive, modified-input, modified-structural, new.
    private static let changedRowLines = [
        "  silenced             LibTests.LibTests/skipsLater()  markers: disabled, with-known-issue",
        "  dropped              LibTests.Whole/both()  "
            + "possible split: LibTests.Split/partOne(), LibTests.Split/partTwo()",
        "  modified-assertive   LibTests.LibTests/addsNumbers()  (looser); why: operator == → <=",
        "  modified-input       LibTests.LibTests/parses(input:)  why: arguments: changed; "
            + "2 cases added, 1 removed (static); flags: config-dependent",
        "  modified-structural  LibTests.LibTests/structural()",
        "  new                  LibTests.Split/partOne()  possible split: LibTests.Whole/both(); "
            + "flags: config-dependent, randomised-inputs",
        "  new                  LibTests.Split/partTwo()  possible split: LibTests.Whole/both()",
    ]

    /// D24: the support-affected rows collapsed to one line for the target, then its causes.
    private static let collapsedLines = [
        "  support-affected     LibTests: 1 test; causes: 1 helper, 1 manifest",
        "    helper    Tests/LibTests/Helpers.swift",
        "    manifest  Package.swift",
    ]

    @Test("Default layout (D24): rows by class, support-affected collapsed per target, hidden count")
    func defaultLayout() {
        let text = ClassificationRenderer.text(result: Self.result, header: Self.header, all: false)
        let expected = Self.headerLines + Self.changedRowLines + Self.collapsedLines + [
            "support-affected rows collapsed per test target (--all lists them)",
            "2 unchanged rows hidden (--all shows them)",
        ]
        #expect(text == expected.joined(separator: "\n") + "\n")
    }

    @Test("--all lists support-affected rows one by one after their target's causes, then unchanged rows")
    func allRows() {
        let text = ClassificationRenderer.text(result: Self.result, header: Self.header, all: true)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let rowLines = lines.drop { $0 != Self.testsLine }.dropFirst().filter { !$0.isEmpty }
        #expect(Array(rowLines) == Self.changedRowLines + Self.collapsedLines + [
            "  support-affected     LibTests.LibTests/renamedTest()  renamed from LibTests.LibTests/oldName(); "
                + "support: 2 causes listed under LibTests",
            "  unchanged            LibTests.LibTests/formatsZero()",
            "  unchanged            LibTests.Moved/same()  renamed from OtherTests.Old/same()",
        ])
        #expect(!text.contains("hidden"))
        #expect(!text.contains("collapsed"))
    }

    @Test("RP-9: every row line starts with its class word", arguments: [false, true])
    func classWordOnEveryRow(all: Bool) throws {
        let text = ClassificationRenderer.text(result: Self.result, header: Self.header, all: all)
        let lines = text.split(separator: "\n").map(String.init)
        #expect(lines.contains { $0.hasPrefix("  support-affected     LibTests: 1 test;") })
        let collapsed: Set<ChangeClass> = all ? [] : [.unchanged, .supportAffected]
        let shown = Self.result.rows.filter { !collapsed.contains($0.changeClass) }
        for row in shown {
            let line = try #require(lines.first { line in
                line.split(separator: " ").dropFirst().first.map(String.init) == row.key.description
            })
            #expect(line.split(separator: " ").first.map(String.init) == row.changeClass.rawValue)
        }
    }

    @Test("A single hidden unchanged row reads in the singular")
    func singularHidden() {
        var result = Self.result
        result.rows.removeAll { $0.key.name == "same()" }
        let text = ClassificationRenderer.text(result: result, header: Self.header, all: false)
        #expect(text.hasSuffix("\n1 unchanged row hidden (--all shows them)\n"))
        result.rows.removeAll { $0.changeClass == .supportAffected }
        let uncollapsed = ClassificationRenderer.text(result: result, header: Self.header, all: false)
        #expect(!uncollapsed.contains("collapsed"))
    }

    @Test("No line has trailing whitespace")
    func noTrailingWhitespace() {
        for all in [false, true] {
            let text = ClassificationRenderer.text(result: Self.result, header: Self.header, all: all)
            #expect(!text.split(separator: "\n").contains { $0.last == " " })
        }
    }

    @Test("FI-9: no deny-listed phrase anywhere in the text or JSON report")
    func denyList() throws {
        for all in [false, true] {
            let text = ClassificationRenderer.text(result: Self.result, header: Self.header, all: all)
            #expect(DenyList.violations(in: text).isEmpty)
        }
        let empty = ClassificationResult(rows: [], changedPaths: [], disclosures: [], warnings: [])
        let emptyText = ClassificationRenderer.text(result: empty, header: Self.header, all: false)
        #expect(DenyList.violations(in: emptyText).isEmpty)
        let data = try ClassificationRenderer.json(result: Self.result, header: Self.header)
        let json = try #require(String(bytes: data, encoding: .utf8))
        #expect(DenyList.violations(in: json).isEmpty)
    }

    @Test("NFR-1: text and JSON are byte-identical across renders")
    func deterministic() throws {
        let first = try ClassificationRenderer.json(result: Self.result, header: Self.header)
        let second = try ClassificationRenderer.json(result: Self.result, header: Self.header)
        #expect(first == second)
        let firstText = ClassificationRenderer.text(result: Self.result, header: Self.header, all: true)
        let secondText = ClassificationRenderer.text(result: Self.result, header: Self.header, all: true)
        #expect(firstText == secondText)
    }

    @Test("JSON: schema_version, header and result at the top level, sorted keys, unescaped slashes")
    func jsonShape() throws {
        let data = try ClassificationRenderer.json(result: Self.result, header: Self.header)
        let text = try #require(String(bytes: data, encoding: .utf8))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object.keys.sorted() == ["header", "result", "schema_version"])
        #expect(object["schema_version"] as? String == "0.1")
        let headerObject = try #require(object["header"] as? [String: Any])
        #expect(headerObject["base"] as? String == Self.baseSHA)
        #expect(headerObject["baseSelection"] as? String == "merge-base of HEAD and main")
        #expect(headerObject["toolVersion"] as? String == "0.1.0-dev")
        #expect(headerObject["profile"] as? String == "swift")
        #expect(headerObject["profileVersion"] as? String == "0.2.0-test")

        #expect(text.contains("\"Tests/LibTests/Fixtures/input.json\""))
        #expect(!text.contains("\\/"))
        #expect(text.contains("\"class\" : \"modified-assertive\""))
        let headerIndex = try #require(text.range(of: "\"header\"")).lowerBound
        let resultIndex = try #require(text.range(of: "\"result\"")).lowerBound
        let schemaIndex = try #require(text.range(of: "\"schema_version\"")).lowerBound
        #expect(headerIndex < resultIndex && resultIndex < schemaIndex)
    }

    @Test("JSON decodes back to the same report")
    func jsonRoundTrip() throws {
        let data = try ClassificationRenderer.json(result: Self.result, header: Self.header)
        let decoded = try JSONDecoder().decode(ClassificationReport.self, from: data)
        #expect(decoded == ClassificationReport(header: Self.header, result: Self.result))
    }
}
