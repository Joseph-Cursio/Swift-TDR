import TDReviewCore
import Testing

/// E123: a call is of the test that Swift's lookup finds, and of no other.
@Suite("Which test a call is of (E123)")
struct CalledTestLookupTests {
    private static let inner = "@Test func inner() { _ = alpha() }"

    private static func linking(_ source: String) -> [String] { CalledTestFixture.linking(["T": source]) }

    @Test("A test-support target doesn't see the tests")
    func supportTarget() {
        let found = CalledTestFixture.linking(
            ["T": "import TestKit\n\(Self.inner)\n@Test func outer() { check() }\n@Test func other() { inner() }"],
            support: "func inner() {}\npublic func check() { inner() }"
        )
        #expect(found == ["inner()", "other()"])
    }

    @Test("A class of a test-support target is no unseen superclass, and what it declares hides", arguments: [
        ("", ["CaseTests.testX", "inner()"]), ("public var inner: () -> Void = {}", ["inner()"]),
    ])
    func supportBase(member: String, expected: [String]) {
        let found = CalledTestFixture.linking(
            ["T": "\(Self.inner)\nfinal class CaseTests: KitCase { func testX() { inner() } }"],
            support: "import XCTest\nopen class KitCase: XCTestCase { \(member) }"
        )
        #expect(found == expected)
    }

    @Test("A type whose members the target doesn't show ends the lookup; XCTestCase doesn't", arguments: [
        ("extension Cart { func check() { inner() } }", "Cart().check()", false),
        ("final class Job: Work { func check() { inner() } }", "Job().check()", false),
        ("extension XCTestCase { func check() { inner() } }", "XCTestCase().check()", true),
        ("struct Own { func check() { inner() } }", "Own().check()", true),
        ("struct Own: Sendable {}\nextension Own { func check() { inner() } }", "Own().check()", true),
    ])
    func unseenMembers(helper: String, call: String, links: Bool) {
        let found = Self.linking("\(helper)\n\(Self.inner)\n@Test func outer() { \(call) }")
        #expect(found == ["inner()"] + (links ? ["outer()"] : []))
    }

    @Test("In a type declared in the body only a call on a named type counts", arguments: [
        ("struct Fake { func inner() {}; func go() { inner() } }; Fake().go()", false),
        ("struct Fake { func inner() {}; func go() { self.inner() } }; Fake().go()", false),
        ("struct Fake { func go() { First().inner() } }; Fake().go()", true),
        ("struct Fake {}; inner()", true),
        ("struct First { func inner() {} }; First().inner()", false),
        ("typealias First = Fake; First().inner()", false),
    ])
    func localType(body: String, links: Bool) {
        let found = Self.linking("@Suite struct First {\n\(Self.inner)\n@Test func outer() { \(body) }\n}")
        #expect(found == ["First.inner()"] + (links ? ["First.outer()"] : []))
    }

    @Test("A local function's recursion is its own; a call of the test's overload is not")
    func recursion() {
        let counted = "@Test(arguments: [1]) func inner(_ value: Int) { _ = alpha() }"
        #expect(Self.linking("""
            \(counted)
            @Test func outer() { func inner(_ value: Int) { inner(value - 1) }; inner(1) }
            """) == ["inner(_:)"])
        #expect(Self.linking("\(counted)\n@Test func inner() { inner(1) }") == ["inner()", "inner(_:)"])
        #expect(Self.linking("""
            \(counted)
            @Test func inner() { func inner(_ value: Int) { inner(value - 1) }; inner(1) }
            """) == ["inner(_:)"])
    }

    @Test("A property or a nested type of the name comes before a test at file scope", arguments: [
        "let inner: () -> Void = {}", "struct inner {}", "typealias inner = Int", "let (inner, other) = pair",
    ])
    func hidden(member: String) {
        #expect(Self.linking("""
            \(Self.inner)
            @Suite struct First {
                \(member)
                @Test func outer() { inner() }
            }
            """) == ["inner()"])
    }

    @Test("An enum's case comes before a test at file scope")
    func enumCase() {
        #expect(Self.linking("""
            @Test(arguments: [1]) func inner(_ value: Int) { _ = alpha() }
            enum Kind { case inner(Int); static func make() -> Kind { inner(1) } }
            @Test func outer() { _ = Kind.make() }
            """) == ["inner(_:)"])
    }

    @Test("What another file keeps private hides nothing", arguments: [
        ("struct Hold { private var inner = 3 }", "extension Hold { @Test func outer() { inner() } }"),
        ("struct Hold {}\nprivate extension Hold { struct inner {} }",
         "extension Hold { @Test func outer() { inner() } }"),
        ("private struct Hold { var inner = 3 }", "private struct Hold { @Test func outer() { inner() } }"),
    ])
    func privateMemberElsewhere(declared: String, caller: String) {
        let found = CalledTestFixture.linking(["T": "\(declared)\n\(Self.inner)", "U": caller])
        #expect(found == ["Hold.outer()", "inner()"])
    }

    @Test("A type another file keeps private is not the one named")
    func privateTypeElsewhere() {
        let found = CalledTestFixture.linking([
            "T": "enum Outer {}\nprivate extension Outer { struct First {} }\n@Suite struct First { \(Self.inner) }",
            "U": "extension Outer { @Test static func outer() { First().inner() } }",
        ])
        #expect(found == ["First.inner()", "Outer.outer()"])
    }

    @Test("An initializer's parameter is no call of the test, its member may be")
    func initializerParameter() {
        #expect(Self.linking("""
            @Suite struct First {
                init(inner: () -> Void = {}) { inner() }
                @Test func inner() { _ = alpha() }
                @Test func outer() {}
            }
            """) == ["First.inner()"])
        #expect(Self.linking("""
            @Suite struct First {
                init(inner: () -> Void = {}) { self.inner() }
                @Test func inner() { _ = alpha() }
                @Test func outer() {}
            }
            """) == ["First.inner()", "First.outer()"])
    }

    @Test("A call in a test's attributes is its own, not its caller's")
    func callInAttributes() {
        #expect(Self.linking("""
            @Test func inner() -> Int { alpha() }
            @Test(arguments: [inner()]) func middle(_ value: Int) {}
            @Test func outer() { middle(1) }
            """) == ["inner()", "middle(_:)"])
        #expect(Self.linking("""
            @Test func inner() -> Int { alpha() }
            @Test(arguments: [inner()]) func middle(_ value: Int) {}
            """) == ["inner()", "middle(_:)"])
    }

    @Test("A closure may fit a parameter whose type is a typealias")
    func closureArgument() {
        #expect(Self.linking("""
            typealias Work = () -> Void
            @Test(arguments: [{}]) func inner(_ work: Work) { _ = alpha() }
            @Test func outer() { inner { } }
            """) == ["inner(_:)", "outer()"])
    }

    @Test("Each type around the call is searched, but not around the type an extension extends")
    func typesAround() {
        #expect(Self.linking("""
            enum Outer {
                @Test static func inner() { _ = alpha() }
                @Suite struct Second {
                    @Test func written() { inner() }
                }
            }
            @Test func inner() {}
            extension Outer.Second {
                @Test func extended() { inner() }
            }
            """) == ["Outer.Second.written()", "Outer.inner()"])
    }

    @Test("A named type is looked up from the innermost type out")
    func nearestType() {
        #expect(Self.linking("""
            @Suite struct First { @Test func inner() {} }
            enum Outer {
                @Suite struct First { \(Self.inner) }
                @Test static func near() { First().inner() }
            }
            @Test func far() { First().inner() }
            """) == ["Outer.First.inner()", "Outer.near()"])
    }

    @Test("What a private extension or a private type declares is seen in its own file only", arguments: [
        ("struct Hold {}\nprivate extension Hold { \(inner) }",
         "extension Hold { @Test func outer() { inner() } }", false),
        ("struct Hold {}\nprivate extension Hold { @Test internal func inner() { _ = alpha() } }",
         "extension Hold { @Test func outer() { inner() } }", true),
        ("struct Hold {}\nprivate extension Hold { struct Deep { @Test internal func inner() { _ = alpha() } } }",
         "@Test func outer() { Hold.Deep().inner() }", false),
        ("private struct Hold { \(inner) }",
         "private struct Hold { @Test func inner() {} }\n@Test func outer() { Hold().inner() }", false),
        ("private struct Hold {}\nextension Hold { \(inner) }",
         "private struct Hold {}\nextension Hold { @Test func inner() {} }\n@Test func outer() { Hold().inner() }",
         false),
        ("@Suite struct Hold { @Test private func inner() { _ = alpha() } }",
         "@Test func outer() { Hold().inner() }", false),
    ])
    func privateElsewhere(called: String, caller: String, links: Bool) {
        let found = CalledTestFixture.linking(["T": called, "U": caller])
        #expect(found.contains { $0.hasSuffix("inner()") })
        #expect(found.contains { $0.hasSuffix("outer()") } == links)
        let type = called.contains("Deep") ? "Hold.Deep" : "Hold"
        let same = CalledTestFixture.linking(["T": called + "\n@Test func same() { \(type)().inner() }"])
        #expect(same.contains("same()"))
    }

    @Test("A value made on the spot, however it is spelled", arguments: [
        "First.init().inner()", "First()!.inner()", "(await First()).inner()", "First.inner()", "First<Int>().inner()",
        "(try? First())?.inner()",
    ])
    func madeOnTheSpot(call: String) {
        #expect(Self.linking("""
            @Suite struct First { \(Self.inner) }
            @Test func outer() async { \(call) }
            """) == ["First.inner()", "outer()"])
    }

    @Test("Backticks and `#if` don't hide a test")
    func backticks() {
        let found = Self.linking("""
            @Suite struct First {
                #if os(macOS)
                @Test func `repeat`() { _ = alpha() }
                #endif
                @Test func outer() { `repeat`() }
            }
            """)
        #expect(found.contains("First.outer()"))
    }

    @Test("A test called on a suite whose name needs backticks is linked")
    func backtickedSuite() {
        let found = Self.linking("""
            @Suite struct `My suite` {
                @Test func inner() { _ = alpha() }
            }
            @Test func outer() { `My suite`().inner() }
            """)
        #expect(found.contains("outer()"))
    }
}
