import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D9 (#48): a test that moves to another target with its text unchanged, and there finds another resource of the same
/// name or another test-support target's helper.
@Suite("A test that moves to a target with other surroundings (D9, #48)")
struct MovedTestSurroundingsTests {
    private static let lib = "Tests/LibTests/"
    private static let other = "Tests/OtherTests/"
    private static let key = "OtherTests.Bee/sum()"

    private static func manifest(_ support: [String], lib: String, other: String) -> String {
        let targets = support.map { ".target(name: \"\($0)\", dependencies: [\"Lib\"])" }
        return """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(name: "Lib", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
            .target(name: "Lib"),
            \(targets.map { $0 + "," }.joined(separator: "\n"))
            .testTarget(name: "LibTests", dependencies: ["Lib", \(lib)]),
            .testTarget(name: "OtherTests", dependencies: ["Lib", \(other)]),
        ])
        """
    }

    /// The rows after `test` moves from a suite of one target to one of the other, beside `files`, which stay.
    private static func rows(
        _ test: String,
        _ files: [String: String],
        manifest: String = manifest([], lib: "", other: ""),
        imports: (lib: String, other: String) = ("", "")
    ) throws -> [ClassifiedRow] {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        func write(_ first: String, _ second: String) throws {
            try fixture.write(lib + "T.swift", imports.lib + MovedTestReachTests.suite("A", first))
            try fixture.write(other + "O.swift", imports.other + MovedTestReachTests.suite("Bee", second))
        }
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Lib/Lib.swift", "public func rate() -> Int { 10 }\n")
        for (path, text) in files {
            try fixture.write(path, text)
        }
        try write(test, "")
        let base = try fixture.commit("base")
        try write("", test)
        let head = try fixture.commit("head")
        return try SwiftClassification.classify(
            repository: fixture.repository, base: base, head: head, packagePrefix: ""
        ).rows
    }

    private static func causes(_ rows: [ClassifiedRow]) throws -> [SupportCause] {
        let others = rows.filter { $0.key.description != key }
        #expect(others.allSatisfy { $0.changeClass == .unchanged })
        let row = try #require(rows.first { $0.key.description == key })
        #expect(row.changeClass == (row.supportCauses.isEmpty ? .unchanged : .supportAffected))
        return row.supportCauses
    }

    private static func reads(_ call: String) -> String {
        "@Test func sum() throws { #expect(try load(Bundle.module.\(call)) == rate()) }"
    }

    private static let literal = reads("url(forResource: \"x\", withExtension: \"json\")")

    @Test("A literal resource name finds a file with other contents", arguments: [
        (literal, "[2]", true), (literal, "[1]", false),
        (reads("path(forResource: \"Data/x\", ofType: \"json\")"), "[2]", true),
        (reads("url(forResource: \"x.json\", withExtension: nil)"), "[2]", true),
        (reads("url(forResource: \"y\", withExtension: \"json\")"), "[2]", false),
        (reads("url(forResource: name, withExtension: \"json\")"), "[2]", false),
    ])
    func resource(test: String, contents: String, isMarked: Bool) throws {
        let rows = try Self.rows(
            test, [Self.lib + "Data/x.json": "[1]", Self.other + "Fixtures/x.json": contents]
        )
        let cause = SupportCause(kind: .resource, path: Self.other + "Fixtures/x.json")
        #expect(try Self.causes(rows) == (isMarked ? [cause] : []))
    }

    @Test("A resource only one target has, or that one has twice with other contents, says nothing")
    func unclearResource() throws {
        let one = [Self.lib + "x.json": "[1]"]
        #expect(try Self.causes(Self.rows(Self.literal, one)).isEmpty)
        let two = one.merging([Self.other + "a/x.json": "[2]", Self.other + "b/x.json": "[3]"]) { $1 }
        #expect(try Self.causes(Self.rows(Self.literal, two)).isEmpty)
    }

    @Test("A resource read by a helper that both targets have")
    func helperResource() throws {
        let load = "func data() -> URL? { Bundle.module.url(forResource: \"x\", withExtension: \"json\") }"
        let rows = try Self.rows("@Test func sum() { #expect(data() != nil) }", [
            Self.lib + "Load.swift": load, Self.other + "Load.swift": load,
            Self.lib + "x.json": "[1]", Self.other + "x.json": "[2]",
        ])
        #expect(try Self.causes(rows) == [SupportCause(kind: .resource, path: Self.other + "x.json")])
    }

    private static let call = "@Test func sum() { #expect(ok(rate())) }"
    private static let strict = "public func ok(_ v: Int) -> Bool { v == 10 }\n"
    private static let loose = "public func ok(_ v: Int) -> Bool { true }\n"

    private static let seen = (lib: "import First\n", other: "import Second\n")

    /// `beside` is in files of the two test targets.
    private static func supported(
        _ test: String,
        _ first: String,
        _ second: String,
        imports: (lib: String, other: String) = seen,
        beside: [String: String] = [:]
    ) throws -> [SupportCause] {
        try causes(rows(
            test, ["Sources/First/H.swift": first, "Sources/Second/H.swift": second].merging(beside) { $1 },
            manifest: manifest(["First", "Second"], lib: "\"First\"", other: "\"Second\""), imports: imports
        ))
    }

    private static let second = [SupportCause(kind: .helper, path: "Sources/Second/H.swift")]

    @Test("Another test-support target's helper")
    func supportTarget() throws {
        #expect(try Self.supported(Self.call, Self.strict, Self.loose) == Self.second)
        #expect(try Self.supported(Self.call, Self.strict, Self.strict).isEmpty)
        #expect(try Self.supported(Self.call, Self.strict, Self.strict + "public func other() {}\n").isEmpty)
        let hidden = "public func ok(_ v: Int) -> Bool { same(v) }\nprivate func same(_ v: Int) -> Bool { v == 10 }\n"
        let changed = hidden.replacing("v == 10", with: "true")
        #expect(try Self.supported(Self.call, hidden, changed) == Self.second)
        #expect(try Self.supported("@Test func sum() { #expect(rate() == 10) }", Self.strict, Self.loose).isEmpty)
    }

    @Test("A test-support target's declaration that the file can't see says nothing")
    func unseenSupport() throws {
        let one = (lib: "import struct First.A\n", other: "import struct Second.B\n")
        for imports in [("", ""), ("import First\n", ""), one] {
            #expect(try Self.supported(Self.call, Self.strict, Self.loose, imports: imports).isEmpty)
        }
        let internals = [Self.strict, Self.loose].map { $0.replacing("public ", with: "") }
        #expect(try Self.supported(Self.call, internals[0], internals[1]).isEmpty)
        #expect(try Self.supported(
            Self.call, internals[0], internals[1],
            imports: ("@testable import First\n", "@testable import Second\n")
        ) == Self.second)
        let packaged = Self.loose.replacing("public", with: "package")
        #expect(try Self.supported(Self.call, Self.strict, packaged) == Self.second)
    }

    @Test("A name that one side's test-support target alone declares may be a library's")
    func oneSidedSupport() throws {
        #expect(try Self.supported(Self.call, "", Self.loose).isEmpty)
        #expect(try Self.supported(Self.call, Self.strict, "").isEmpty)
        let own = Self.lib + "Own.swift"
        #expect(try Self.supported(Self.call, "", Self.loose, beside: [own: Self.strict])
            == [SupportCause(kind: .helper, path: own)])
    }

    @Test("What a test-support target adds to a type from elsewhere counts by the names the test uses")
    func supportExtension() throws {
        let test = "@Test func sum() { let v: Int = rate(); #expect(v == 10) }"
        let ten = "public extension Int { var isTen: Bool { self == 10 } }"
        #expect(try Self.supported(test, ten, ten.replacing("self == 10", with: "true")).isEmpty)
        let check = "public extension XCTestCase { func check(_ v: Int) { XCTAssertEqual(v, 10) } }"
        let calls = "import First\nimport Second\nfinal class C: XCTestCase { func testC() { check(rate()) } }"
        for (body, expected) in [("XCTAssertEqual(v, 10)", []), ("_ = v", Self.second)] {
            let changed = check.replacing("XCTAssertEqual(v, 10)", with: body)
                + "\npublic extension XCTestCase { func more() {} }"
            #expect(try Self.supportedClass(calls, check, changed) == expected)
        }
    }

    @Test("An overload that the test doesn't call, in a test-support target, marks nothing")
    func supportOverload() throws {
        let text = "public func ok(_ v: String) -> Bool { v.isEmpty }\n"
        let both = Self.manifest(["First", "Second"], lib: "\"First\"", other: "\"First\", \"Second\"")
        #expect(try Self.causes(Self.rows(
            Self.call, ["Sources/First/H.swift": Self.strict, "Sources/Second/H.swift": text], manifest: both,
            imports: (Self.seen.lib, "import First\nimport Second\n")
        )).isEmpty)
        let later = Self.loose.replacing(") ->", with: ") async ->")
        #expect(try Self.supported(Self.call, Self.strict.replacing(") ->", with: ") async ->"), later).isEmpty)
        let near = "public func ok(_ v: Int, by d: Int) -> Bool { v < d }\n"
        let anywhere = near.replacing("v < d", with: "true")
        #expect(try Self.supported(Self.call, Self.strict + near, Self.strict + anywhere).isEmpty)
        #expect(try Self.supported(Self.call, Self.strict + near, Self.loose + near) == Self.second)
        let passed = "@Test func sum() { #expect(ok(rate()) && [rate()].allSatisfy(ok)) }"
        #expect(try Self.supported(passed, Self.strict + near, Self.strict + anywhere) == Self.second)
        let body = "public typealias Body = () -> Int\npublic func ok(_ body: Body) -> Bool { body() == 10 }\n"
        let any = body.replacing("body() == 10", with: "true")
        #expect(try Self.supported("@Test func sum() { #expect(ok { rate() }) }", body, any) == Self.second)
    }

    @Test("A suite's inherited helper is found through another file's import, a global only through the file's own")
    func otherFilesImport() throws {
        let test = "final class C: XCTestCase { func testC() { check(rate()) } }"
        let beside = [Self.lib + "I.swift": "import First\n", Self.other + "I.swift": "import Second\n"]
        let check = "public extension XCTestCase { func check(_ v: Int) { XCTAssertEqual(v, 10) } }"
        let weaker = check.replacing("XCTAssertEqual(v, 10)", with: "_ = v")
        #expect(try Self.supportedClass(test, check, weaker, beside: beside) == Self.second)
        #expect(try Self.supportedClass(test, check, weaker).isEmpty)
        let testable = beside.mapValues { "@testable " + $0 }
        let internals = [check, weaker].map { $0.replacing("public ", with: "") }
        #expect(try Self.supportedClass(test, internals[0], internals[1], beside: testable).isEmpty)
        let global = "public func check(_ v: Int) { XCTAssertEqual(v, 10) }"
        let changed = "public func check(_ v: Int) { _ = v }"
        #expect(try Self.supportedClass(test, global, changed, beside: beside).isEmpty)
    }

    /// `text`, a class with one test, moves to the other target in a file of its own.
    private static func supportedClass(
        _ text: String, _ first: String, _ second: String, beside: [String: String] = [:]
    ) throws -> [SupportCause] {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", manifest(["First", "Second"], lib: "\"First\"", other: "\"Second\""))
        try fixture.write("Sources/First/H.swift", first)
        try fixture.write("Sources/Second/H.swift", second)
        try fixture.write(lib + "T.swift", MovedTestReachTests.suite("A"))
        try fixture.write(other + "O.swift", MovedTestReachTests.suite("Bee"))
        for (path, contents) in beside {
            try fixture.write(path, contents)
        }
        try fixture.write(lib + "C.swift", text)
        let base = try fixture.commit("base")
        try fixture.delete(lib + "C.swift")
        try fixture.write(other + "C.swift", text)
        let head = try fixture.commit("head")
        let rows = try SwiftClassification.classify(
            repository: fixture.repository, base: base, head: head, packagePrefix: ""
        ).rows
        return try #require(rows.first { $0.key.description == "OtherTests.C/testC" }).supportCauses
    }

    @Test("Another test-support target's type")
    func supportType() throws {
        let test = "@Test func sum() { #expect(rate() == Stub().limit) }"
        let stub = "public struct Stub { public init() {}\npublic var limit: Int { 10 } }"
        #expect(try Self.supported(test, stub, stub.replacing("{ 10 }", with: "{ rate() }")) == Self.second)
        #expect(try Self.supported(test, stub, stub).isEmpty)
        let twice = "extension Stub { var twice: Int { limit * 2 } }"
        #expect(try Self.supported(
            test, stub, stub.replacing("{ 10 }", with: "{ rate() }"),
            beside: [Self.lib + "Twice.swift": twice, Self.other + "Twice.swift": twice]
        ) == Self.second)
    }

    @Test("One test-support target for both, or a helper of the test's own target, marks nothing")
    func sameSupport() throws {
        let manifest = Self.manifest(["First"], lib: "\"First\"", other: "\"First\"")
        #expect(try Self.causes(Self.rows(
            Self.call, ["Sources/First/H.swift": Self.strict], manifest: manifest,
            imports: ("import First\n", "import First\n")
        )).isEmpty)
        #expect(try Self.causes(Self.rows(
            Self.call,
            [
                Self.lib + "Own.swift": Self.strict, Self.other + "Own.swift": Self.strict,
                "Sources/First/H.swift": Self.strict, "Sources/Second/H.swift": Self.loose,
            ],
            manifest: Self.manifest(["First", "Second"], lib: "\"First\"", other: "\"Second\""), imports: Self.seen
        )).isEmpty)
    }
}
