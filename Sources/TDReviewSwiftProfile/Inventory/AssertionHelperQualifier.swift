import SwiftSyntax
import TDReviewCore

/// E106: the structural rule for an assertion helper at one revision, over one test target.
///
/// A function H with base name `n` is a candidate when all of these hold:
/// - it has a body and sits directly in a test suite type S (an XCTest class, or a Swift Testing
///   suite: `@Suite` or a type with `@Test` members) or in an extension of S anywhere in the
///   target; nested types are their own suites, and file-scope functions never qualify;
/// - it is not a test, not a lifecycle method (``TestSyntax/lifecycleMethods``), not named like an
///   inherited XCTest method (``inheritedNames``), not an XCTest
///   D6 candidate (a zero-parameter instance method the runner does not discover), and carries
///   none of `override`, `dynamic`, `@objc`, `@IBAction`, `@_dynamicReplacement`, `@_implements`,
///   which framework or selector dispatch could call;
/// - its body does not call `propertyCheck` (D16), so S4's randomised exclusion keeps its meaning;
/// - `n` is declared once in the module: no other support declaration, test, overload, `#if`
///   twin, type or protocol requirement has that base name;
/// - no support declaration refers to `n` (another helper, setUp, a stored property or its
///   closure, a default argument, suite attributes, file-scope code, a nested type's member, H
///   itself), at least one test refers to it, every test that refers to it is a test of S, and
///   each calls it only directly, with arguments that bind to its parameters
///   (``HelperCallVisitor``);
/// - no test that calls it declares, among its body's own statements, a local function with a name
///   H refers to, which the composite body's scope would let capture H's reference.
///
/// A helper called by another helper therefore stays D9 support (no transitive folding).
/// Whether a candidate has an assertion recognised by form is recorded; agreement between the
/// revisions requires one at either side (``SwiftTestInventory``).
enum AssertionHelperQualifier {
    /// What one test target declares, as the qualifier reads it.
    struct Module {
        var name: String
        var helpers: [HelperDeclaration]
        var tests: [DeclaredTest]
        var testKeys: [TestKey]
        var testReferences: [ContextReferences]
        var declarations: [ContextDeclaration]
        var protocolMemberNames: [String]
        var typeNames: [String]
    }

    /// Methods an XCTest class inherits from `XCTestCase`, `XCTest` and `NSObject` that a test calls
    /// bare. A helper with one of these base names may overload it by argument type alone, which
    /// ``CallLabelMatcher`` cannot tell, so it never qualifies.
    static let inheritedNames: Set<String> = [
        "add", "addTeardownBlock", "addUIInterruptionMonitor", "expectation", "fulfillment", "invokeTest",
        "keyValueObservingExpectation", "measure", "measureMetrics", "perform", "record", "recordFailure",
        "removeUIInterruptionMonitor", "run", "startMeasuring", "stopMeasuring", "wait",
        "addObserver", "conforms", "copy", "dictionaryWithValues", "didChange", "didChangeValue",
        "doesNotRecognizeSelector", "forwardingTarget", "isEqual", "isKind", "isMember", "method",
        "mutableArrayValue", "mutableCopy", "mutableOrderedSetValue", "mutableSetValue", "observeValue",
        "removeObserver", "responds", "setValue", "setValuesForKeys", "validateValue", "value", "willChange",
        "willChangeValue",
    ]

    /// Attributes and modifiers that make a function reachable other than by a direct call.
    static let dispatchAttributes: Set<String> = ["objc", "IBAction", "_dynamicReplacement", "_implements"]
    static let dispatchModifiers: Set<String> = ["override", "dynamic"]

    /// The module's candidates, by identity.
    static func candidates(in module: Module) -> [AssertionHelperID: AssertionHelperCandidate] {
        var declared: [String: Int] = [:]
        let testNames = module.tests.map { SwiftDeclarationVisitor.plain($0.function.name) }
        for name in module.declarations.flatMap(\.names) + testNames + module.protocolMemberNames
            + module.typeNames {
            declared[name, default: 0] += 1
        }
        let supportReferences = Set(module.declarations.flatMap(\.references.names))
        var referringTests: [String: [Int]] = [:]
        for (offset, references) in module.testReferences.enumerated() {
            for name in references.names.sorted() {
                referringTests[name, default: []].append(offset)
            }
        }
        var found: [AssertionHelperID: AssertionHelperCandidate] = [:]
        for helper in module.helpers where isEligible(helper) {
            let callers = referringTests[helper.name] ?? []
            guard declared[helper.name] == 1,
                  !supportReferences.contains(helper.name),
                  !callers.isEmpty,
                  callers.allSatisfy({ module.testKeys[$0].suitePath == helper.suitePath }),
                  callers.allSatisfy({ HelperCallVisitor.callsOnlyDirectly(helper, in: module.tests[$0].function) }),
                  !callers.contains(where: { capturesHelperName(helper, caller: module.tests[$0].function) }) else {
                continue
            }
            let extracted = BodyFactsExtractor.extract(from: helper.body, hasSyntaxErrors: helper.function.hasError)
            guard !extracted.callsPropertyCheck else {
                continue
            }
            let id = AssertionHelperID(module: module.name, suitePath: helper.suitePath, name: helper.name)
            found[id] = AssertionHelperCandidate(
                id: id,
                declaration: helper,
                hasRecognisedAssertion: extracted.facts.assertions.contains {
                    $0.relation != AssertionPairComparison.opaqueRelation
                },
                silenceMarkers: extracted.silenceMarkers,
                isConfigDependent: helper.isConfigDependentByPlacement || extracted.containsIfConfig
            )
        }
        return found
    }

    /// Whether `caller` declares, among its body's own statements, a local function with a name
    /// `helper` refers to. In the composite body (``AssertionHelperFolding``) such a function is
    /// visible in the whole top-level statement list, so it would capture the helper's reference to
    /// the suite member of that name. (One nested deeper, or under `#if`, is not in scope there.)
    private static func capturesHelperName(_ helper: HelperDeclaration, caller: FunctionDeclSyntax) -> Bool {
        let names = helper.references.names
        return caller.body?.statements.contains { item in
            guard let function = item.item.as(FunctionDeclSyntax.self) else {
                return false
            }
            return names.contains(function.name.text.filter { $0 != "`" })
        } ?? false
    }

    /// The checks on the declaration alone.
    private static func isEligible(_ helper: HelperDeclaration) -> Bool {
        let function = helper.function
        guard !helper.isUndiscoveredXCTestCandidate,
              !TestSyntax.lifecycleMethods.contains(helper.name),
              !inheritedNames.contains(helper.name),
              !function.modifiers.contains(where: { dispatchModifiers.contains($0.name.text) }) else {
            return false
        }
        let attributes = function.attributes.tokens(viewMode: .sourceAccurate).filter { token in
            token.previousToken(viewMode: .sourceAccurate)?.tokenKind == .atSign
        }
        return !attributes.contains { dispatchAttributes.contains($0.text) }
    }
}
