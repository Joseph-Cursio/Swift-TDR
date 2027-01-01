import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D12: a value made by its constructor, or by a helper that is declared to return it, is no other function's.
@Suite("Locals made by a constructor or a helper (D12)")
struct ConstructorOrHelperTests {
    private static let makers = """
    struct User { static func sample() -> Self? { nil } }
    struct Store<Item> { }
    func makeUser(name: String = "ann") -> User { User(name: name) }
    func findUser(name: String) -> User? { nil }
    func makeStore() async throws -> Ledger.Store<Int> { Store(items: []) }
    func makeBoth() -> (user: User, store: Store<Int>) { (User(), Store()) }
    func makeUsers() -> [User] { [] }
    func usersByName() -> [String: User] { [:] }
    func sharedUser() -> User! { nil }
    enum Shape { case circle(Int), square(Int) }
    func makeCircle() -> Shape { .circle(1) }
    struct Outer { struct Inner { } }
    func makeInner() -> Outer.Inner { Outer.Inner() }
    """

    @Test("A constructor and a helper that returns its type make the same thing, either way round", arguments: [
        ("let u = User(name: \"ann\")", "let u = makeUser(name: \"ann\")"),
        ("let u = User(name: \"ann\")", "let u = findUser(name: \"ann\")!"),
        ("let u = Store(items: [\"a\"])", "let u = try await makeStore()"),
        ("let u = Store<Int>(items: [\"a\"])", "let u = try await makeStore()"),
        ("let u = Store(User(name: \"ann\"))", "let (_, u) = makeBoth()"),
        ("let u = [User(name: \"ann\"), User(name: \"bob\")]", "let u = makeUsers()"),
        ("let u = [\"ann\": User(name: \"ann\")]", "let u = usersByName()"),
        ("let u = User(name: \"ann\")", "let u = sharedUser()"),
        ("let u = User.init(name: \"ann\")", "let u = makeUser(name: \"ann\")"),
        ("let u = User.init(name: \"ann\")", "let u = User(name: \"ann\")"),
        ("let u = Outer.Inner.init(s)", "let u = makeInner()"),
        ("let u = Shape.circle(1)", "let u = makeCircle()"),
        // The asserted function is the same; only what it is given is made another way.
        ("let v = User(name: \"ann\")\nlet u = lint(v.name)", "let v = makeUser(name: \"ann\")\nlet u = lint(v.name)"),
    ])
    func constructorOrHelper(one: String, other: String) throws {
        let declared = "\(Self.makers)\n\(OtherFunctionTests.both)"
        for check in ["#expect(u.isEmpty)", "#expect(u.age == 30)"] {
            for (base, head) in [(one, other), (other, one)] {
                let comparison = try OtherFunctionTests.compare(
                    "\(base)\n\(check)", "\(head)\n\(check)", declared: declared
                )
                #expect(comparison.kind != .assertive, "\(base) → \(head)")
            }
        }
    }

    @Test("Another function is changed whatever it returns, and whatever else is made another way", arguments: [
        ("let u = makeUser()", "let u = User.sample()"),
        ("let u = Store()", "let u = makeUser()"),
        ("let u = Store()", "let u = makeUsers()"),
        ("let u = User.init(s)", "let u = Store.init(s)"),
        ("let u = User.init(s)", "let u = makeStore()"),
        ("let u = Shape.circle(s)", "let u = Shape.square(s)"),
        ("let u = Shape.circle(s)", "let u = makeUser()"),
        ("let u = [validate(s)]", "let u = [lint(s)]"),
        ("let v = [User(s)]\nlet u = validate(v)", "let v = makeUsers()\nlet u = lint(v)"),
        ("let u = validate(User())", "let u = lint(makeUser())"),
        ("let u = Store.first(s)", "let u = makeStore()"),
    ])
    func stillAnotherFunction(one: String, other: String) throws {
        let first = "extension Store { static func first(_ s: S) -> User? { nil } }"
        let declared = "\(Self.makers)\n\(OtherFunctionTests.both)\n\(first)"
        for (base, head) in [(one, other), (other, one)] {
            BodyFixture.expectAssertive(
                try OtherFunctionTests.compare(
                    "\(base)\n#expect(u.ok)", "\(head)\n#expect(u.ok)", declared: declared
                ),
                .changed
            )
        }
    }
}
