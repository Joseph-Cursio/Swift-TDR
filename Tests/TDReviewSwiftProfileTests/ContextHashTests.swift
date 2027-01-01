import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// SW-14, ID-1: the context members and context hash of a test (E78).
@Suite("Context hash and members (SW-14, ID-1)")
struct ContextHashTests {
    /// One target: a helper chain, an XCTest case with setUp and a stored property, and a Swift
    /// Testing suite with init, a stored property, attributes and a resource literal.
    private static func source(
        helper: String = "1",
        setUp: String = "value = 1",
        property: String = "0",
        initializer: String = "",
        trait: String = ".tags(.ledger)",
        attributes: String = ".serialized",
        resource: String = "ledger",
        deinitializer: String = "",
        tearDown: String = ""
    ) -> String {
        """
        import Testing
        import XCTest
        import Foundation

        func makeLedger() -> Int { inner() }
        func inner() -> Int { \(helper) }
        func unrelated() -> Int { 9 }
        func fixtureURL() -> URL? { Bundle.module.url(forResource: "\(resource)", withExtension: "json") }

        final class LedgerCase: XCTestCase {
            var value = \(property)
            override func setUp() { \(setUp) }
            override func tearDown() async throws { \(tearDown) }
            func testTotal() { XCTAssertEqual(makeLedger(), value) }
        }

        @Suite(\(attributes)) struct LedgerSuite {
            let count = \(property)
            init() { \(initializer) }
            @Test(\(trait)) func reads() throws {
                #expect(fixtureURL() != nil)
            }
            @Test func plain() { #expect(count == 0) }
        }

        final class Holder { deinit { \(deinitializer) } }
        """
    }

    private static func entries(_ source: String) -> [String: InventoryEntry] {
        let entries = SwiftTestInventory.entries(
            inSource: source, file: "Tests/LedgerTests/L.swift", module: "LedgerTests"
        )
        return Dictionary(uniqueKeysWithValues: entries.map { ($0.key.name, $0) })
    }

    @Test("Members: setUp and tearDown, a stored property, transitive helpers, init, attributes, trait, resource")
    func members() throws {
        let entries = Self.entries(Self.source())
        let total = try #require(entries["testTotal"])
        #expect(total.contextMembers == [
            "attributes:LedgerCase",
            "decl:LedgerCase.setUp",
            "decl:LedgerCase.tearDown",
            "decl:LedgerCase.value",
            "decl:inner",
            "decl:makeLedger",
        ])
        let reads = try #require(entries["reads()"])
        #expect(reads.contextMembers == [
            "attributes:LedgerSuite",
            "decl:LedgerSuite.count",
            "decl:LedgerSuite.init",
            "decl:fixtureURL",
            "resource:ledger.json",
            "trait:.tags(.ledger)",
        ])
        #expect(!total.contextHash.isEmpty)
        #expect(total.contextHash != reads.contextHash)
    }

    @Test("Formatting a member is not a change")
    func formatting() throws {
        let base = Self.entries(Self.source())
        let reformatted = Self.source()
            .replacingOccurrences(of: "{ inner() }", with: "{\n    inner()   // the chain\n}")
        let head = Self.entries(reformatted)
        #expect(base["testTotal"]?.contextHash == head["testTotal"]?.contextHash)
    }

    @Test("Each member kind changes the context hash and leaves the body hash", arguments: [
        ("testTotal", "helper", source(helper: "2")),
        ("testTotal", "setUp", source(setUp: "value = 2")),
        ("testTotal", "tearDown", source(tearDown: "value = 3")),
        ("testTotal", "stored property", source(property: "5")),
        ("reads()", "init", source(initializer: "print(1)")),
        ("reads()", "trait", source(trait: ".tags(.money)")),
        ("reads()", "suite attributes", source(attributes: ".tags(.slow)")),
        ("reads()", "resource literal (in a reached helper)", source(resource: "money")),
    ])
    func memberKind(test: String, kind: String, changed: String) throws {
        let base = try #require(Self.entries(Self.source())[test])
        let head = try #require(Self.entries(changed)[test])
        #expect(base.contextHash != head.contextHash, "\(kind)")
        #expect(base.bodyHash == head.bodyHash, "\(kind)")
    }

    @Test("A change outside the context leaves the hash")
    func unrelatedChange() throws {
        let base = Self.entries(Self.source())
        let head = Self.entries(Self.source().replacingOccurrences(of: "{ 9 }", with: "{ 10 }"))
        #expect(base["testTotal"]?.contextHash == head["testTotal"]?.contextHash)
        #expect(base["plain()"]?.contextHash == head["plain()"]?.contextHash)
        let deinitChanged = Self.entries(Self.source(deinitializer: "print(2)"))
        #expect(base["reads()"]?.contextHash == deinitChanged["reads()"]?.contextHash)
    }

    @Test("A type the test names reaches its init and stored properties")
    func typeReach() throws {
        let source = """
            import Testing
            struct Fixture {
                var seed = 1
                init() {}
                func make() -> Int { seed }
            }
            @Test func usesFixture() { #expect(Fixture().seed == 1) }
            """
        let entries = SwiftTestInventory.entries(inSource: source, file: "Tests/T/A.swift", module: "T")
        let entry = try #require(entries.first)
        #expect(entry.contextMembers == ["decl:Fixture.init", "decl:Fixture.seed"])
    }

    @Test("An inherited XCTest identity gets the subclass's and the ancestor's setUp")
    func inherited() throws {
        let source = """
            import XCTest
            class BaseCase: XCTestCase {
                override func setUp() { }
                func testShared() { XCTAssertTrue(true) }
            }
            final class LedgerCase: BaseCase {
                var extra = 1
            }
            """
        let entries = SwiftTestInventory.entries(inSource: source, file: "Tests/T/A.swift", module: "T")
        let inherited = try #require(entries.first { $0.key.suitePath == ["LedgerCase"] })
        #expect(inherited.contextMembers.contains("decl:BaseCase.setUp"))
        #expect(inherited.contextMembers.contains("decl:LedgerCase.extra"))
    }

    /// An XCTest class with the class-level setUp/tearDown pair; `shared` is the value the
    /// class-level setUp assigns.
    private static func classSetUpSource(shared: String = "1") -> String {
        """
        import XCTest
        final class ClassSetUpCase: XCTestCase {
            static var shared = 0
            override class func setUp() { super.setUp(); shared = \(shared) }
            override class func tearDown() { shared = 0; super.tearDown() }
            func testA() { XCTAssertEqual(Self.shared, 1) }
        }
        """
    }

    @Test("XCTest's class-level setUp and tearDown are members, and editing one changes the hash")
    func classLevelLifecycle() throws {
        let entries = SwiftTestInventory.entries(
            inSource: Self.classSetUpSource(), file: "Tests/T/A.swift", module: "T"
        )
        let base = try #require(entries.first)
        #expect(base.contextMembers.contains("decl:ClassSetUpCase.setUp"))
        #expect(base.contextMembers.contains("decl:ClassSetUpCase.tearDown"))
        let changed = SwiftTestInventory.entries(
            inSource: Self.classSetUpSource(shared: "2"), file: "Tests/T/A.swift", module: "T"
        )
        let head = try #require(changed.first)
        #expect(base.contextHash != head.contextHash)
        #expect(base.bodyHash == head.bodyHash)
    }

    @Test("A read with a computed name is the anyResource member; a literal read is its name (E79)")
    func computedResourceName() throws {
        let source = """
            import Foundation
            import Testing
            func load(_ name: String) -> URL? { Bundle.module.url(forResource: name, withExtension: "json") }
            func first() -> URL? { Bundle.module.url(forResource: nil, withExtension: "json") }
            func all() -> [URL] { Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [] }
            func root() -> URL? { Bundle.module.resourceURL }
            @Test func literal() { #expect(Bundle.module.url(forResource: "data", withExtension: "json") != nil) }
            @Test func viaHelper() { #expect(load("data") != nil) }
            @Test func viaNil() { #expect(first() != nil) }
            @Test func viaList() { #expect(!all().isEmpty) }
            @Test func viaRoot() { #expect(root() != nil) }
            """
        let entries = Dictionary(
            uniqueKeysWithValues: SwiftTestInventory.entries(inSource: source, file: "Tests/T/A.swift", module: "T")
                .map { ($0.key.name, $0.contextMembers.filter(ContextMember.isResource)) }
        )
        #expect(entries["literal()"] == ["resource:data.json"])
        for name in ["viaHelper()", "viaNil()", "viaList()", "viaRoot()"] {
            #expect(entries[name] == [ContextMember.anyResource], "\(name)")
        }
    }

    @Test("Support items carry their declared names, which the core spells as members")
    func supportItemNames() throws {
        let snapshot = SwiftTestInventory.snapshot(
            of: [SourceFile(path: "Tests/LedgerTests/L.swift", contents: Self.source())]
        )
        let names = snapshot.supportItems.map(\.names)
        #expect(names.contains(["makeLedger"]))
        #expect(names.contains(["init"]))
        let value = try #require(snapshot.supportItems.first { $0.names == ["value"] })
        #expect(ContextMember.members(of: value) == ["decl:LedgerCase.value"])
    }

    @Test("Tests that reach the same declarations differ by their own traits and resources only")
    func ownLines() throws {
        let entries = Self.entries("""
        import Testing
        import Foundation
        func shared() -> Int { 1 }
        func ledger() -> URL? { Bundle.module.url(forResource: "a", withExtension: "txt") }
        @Test func plain() { #expect(shared() == 1) }
        @Test func again() { #expect(shared() == 1) }
        @Test(.tags(.slow)) func tagged() { #expect(shared() == 1) }
        @Test func zipped() { #expect(shared() == 1 && Bundle.module.url(forResource: "z", withExtension: nil) != nil) }
        @Test func same() { #expect(shared() == 1 && Bundle.module.url(forResource: "a", withExtension: "txt") != nil) }
        """)
        let shared = "decl:shared\tfunc shared ( ) -> Int { 1 }"
        let expected = [
            "plain()": [shared], "again()": [shared],
            "tagged()": [shared, "trait:.tags(.slow)\t.tags(.slow)"],
            "zipped()": [shared, "resource:z"],
            // `ledger()` names the resource too, but this test doesn't reach it.
            "same()": [shared, "resource:a.txt"],
        ]
        for (name, lines) in expected {
            let entry = try #require(entries[name])
            #expect(entry.contextMembers == lines.map { String($0.prefix { $0 != "\t" }) }, "\(name)")
            #expect(entry.contextHash == ContentHash.sha256(lines.joined(separator: "\n")), "\(name)")
        }
    }

    @Test("A trait or resource keeps its own bytes beside an equal one spelled differently")
    func spellings() throws {
        let (composed, decomposed) = ("\u{E9}", "e\u{301}")
        func resource(_ name: String) -> String {
            "Bundle.module.url(forResource: \"\(name)\", withExtension: nil)"
        }
        let entries = Self.entries("""
        import Testing
        import Foundation
        func unused() -> URL? { \(resource(composed)) }
        @Test func reads() { #expect(\(resource(decomposed)) != nil) }
        @Test(.bug("\(composed)")) func first() { #expect(true) }
        @Test(.bug("\(decomposed)")) func second() { #expect(true) }
        """)
        func bug(_ name: String) -> String { "trait:.bug(\"\(name)\")\t.bug(\"\(name)\")" }
        let expected = [
            "reads()": "resource:" + decomposed, "first()": bug(composed), "second()": bug(decomposed),
        ]
        for (name, line) in expected {
            let entry = try #require(entries[name])
            #expect(entry.contextHash == ContentHash.sha256(line), "\(name)")
            let member = try #require(entry.contextMembers.first)
            #expect(Array(member.utf8) == Array(line.utf8.prefix { $0 != UInt8(ascii: "\t") }), "\(name)")
        }
    }
}
