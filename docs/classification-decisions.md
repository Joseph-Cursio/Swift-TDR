# Change classification: implementation decisions

Scope: the first increment of test change classification (PRD §6.3–6.4, §7.2–7.3,
§12.4). Where the PRD is silent or contradicts itself, this file records the choice
made and why. Requirement IDs refer to `docs/TDR PRD v1.0.md`.

## What this increment builds

| Area | Built | Deferred (disclosed in the header) |
|---|---|---|
| Identity matching | Key match; identical-body rename/move, one-to-one (ID-5, ID-6) | Similarity matching (SW-18, M3); manual mapping (ID-7); commit chaining (ID-8) |
| Body comparison | Structural / assertive / input with direction (CL-3, SW-16, SW-16a) | Harness-literal directions (SW-16b, gated on VA-9) |
| Silenced | SW-15 markers except property-test ones; "no longer discoverable" (CL-5) | `propertyCheck(count: 0)`, SwiftPropertyLaws `suppressions:` (P1) |
| Support-affected | Target-level over-approximation (CL-2) from changed paths, non-test code in test files, manifest changes, and SW-10 test-support targets (D19); opt-in `--support-scope callgraph` over the context hash's members (SW-14, `narrowed`; E78, E79 in execution-decisions.md) | The manifest declaration diff (SW-9); IndexStoreDB call graph (P2) |
| Paths | Every changed path gets an IN-6 class from a syntactic read of `Package.swift`, else by SwiftPM convention (D19); under the convention, a file SwiftPM would not build is other (E99 in execution-decisions.md), a non-static manifest's literal target calls keep their roots (D25), and a lone target may take all of `Sources/` or `Tests/` (D26) | `swift package describe` (runs the manifest, so untrusted, NFR-8) |
| Flags | `location-dependent`, `config-dependent` (syntactic), `randomised-inputs` + parsed `count:`, static case delta (ID-4) | Per-arm evaluated conditions (CL-6, SW-17) |
| Expectation-rerecorded | — | CL-4 (M3). Snapshot changes read as Support-affected meanwhile |
| Classifier contradiction | — | CL-8 needs outcomes; lands with execution |
| Production diff summary | — | CL-7 (hunks, changed symbols, test-only / production-only) |

## Decisions

**D1. Renamed/Moved is a match, not a class.** `class` is always one of the §6.4 body
classes (or New / Dropped / Silenced). A rename or move is recorded in `match`
(`method: identical-body`, `score: 1.0`, `threshold: 1.0`). Same-key pairs record
`method: key`, `score: 1.0`, `threshold: 1.0`. So CL-1 holds: one class per row, and
class counts sum to distinct identities after matching. Split/Merged become Dropped +
New linked by `possible-split`.

**D2. Identical-body ambiguity is a split.** When one body hash is shared by more than
one unmatched base test or more than one unmatched head test, nothing matches. Every
base test in the group becomes Dropped and every head test New, each linked to the
others with `possible-split`. Empty bodies never match by hash, because any two empty
tests would. Matching needs the same framework but allows a different module (a move
between targets). Reason: a false merge hides a drop (§6.3, SM-3).

**D3. Precedence:** Silenced > Modified-* > Support-affected > Unchanged. Silenced is a
disguised drop and is read on the base tree, so it wins over any body edit (wrapping a
body in `withKnownIssue` also changes the hash). A modified row still records any
support causes it has.

**D4. Silence markers count only when newly added on a test present at both
revisions.** A new test that is born silenced is New (N5 reads it). Removing a marker is
not Silenced. A suite trait (`@Suite(.disabled)`) is a marker for every test in that
suite. Markers: `.disabled`, `.enabled(if:)`, `withKnownIssue` (with
`isIntermittent:` as a separate marker), `XCTSkip` / `XCTSkipIf` / `XCTSkipUnless`,
`XCTExpectFailure`, a retry loop, `conditional-compilation` (one occurrence per `#if` clause
enclosing the test declaration, so newly nesting a test in another `#if` is Silenced, even
inside a file already wrapped in `#if canImport(Testing)`), and `compiled-out` (an enclosing
clause can never be active: `#if false`, `#if 0`, or the `#else` of `#if true`; so changing
`#if DEBUG` to `#if false` is Silenced). A marker doesn't say whether a condition is real: `.disabled()` and
`.disabled(if: isCI)` have the same one, and that a test is plainly switched off is a fact of its own (E141). It is
compared too (E147): a test that is plainly off now and wasn't is Silenced without a new marker, and a test that was
plainly off can't be, but for the two exceptions that E147 names. For an
inherited XCTest identity (D21) the
placement is the concrete subclass's (and every intermediate class's), not only the
ancestor method's.
Markers are counted **per occurrence**, not deduplicated: a second `withKnownIssue` or a
second `XCTSkipIf` is a newly added marker. Attribute and suite markers count once each.
Suite markers reach every test of the suite, including tests in extensions of the type in any
file of the target. `XCTSkip` / `XCTExpectFailure` in `setUp` / `setUpWithError` (or the suite
`init`) are markers for every test of that class and its subclasses.

**D5. A retry loop** is a `for`, `while` or `repeat` loop whose body contains an
assertion and also a `break`, `return` or `continue`. A loop over cases with no early
exit is not a retry loop. This is syntactic and may need tuning.

**D6. No longer discoverable means Silenced.** The inventory also lists *undiscovered
candidates*: no-parameter instance methods in an `XCTestCase` subclass whose names don't
start with `test`, or that XCTest doesn't run although they do (E130), and functions without `@Test` inside a type that has `@Test` members
or an `@Suite` attribute. An unmatched base test becomes Silenced (marker
`no-longer-discoverable`) when a candidate in the same module and suite path either has
an identical non-empty body or a related name, and the candidate is not already present
unchanged (same key and body hash) among the base revision's undiscovered candidates: the same name; the base name without its
`test` prefix, ignoring case; or a name containing the base name, ignoring case (e.g.
`DISABLED_testFoo`, `xtestFoo`), but not one that only continues it (`testFooData`, E130). Matching order: same key, then identical body among
discovered tests (ID-5), then this D6 pass, so a pure rename is never read as Silenced.
Four more kinds of candidate need both revisions, so the
inventory of one does not list them (#38, #48):
- *The class stopped being an XCTestCase*: every method of a class that was an XCTest class (D21) at base and at
  head is neither one nor a Swift Testing suite, with the methods it inherits in the target.
- *The file is left out of its target*: every test and candidate in a Swift file that a test target excludes or
  takes as a resource (D19, and D25 for a manifest that is not static).
- *The file left every target* (`Tests/T/A.swift` → `Disabled/A.swift`, `FilesOutsideTargets`): the same, for a
  head Swift file of class `other` with the file name of a test file that is no test file at head, read as part of
  the target that file was in. Several targets that each lost a file of the name are told apart by the file's text.
  Another file can have the name (Xcode's templates give an example app's `LibTests.swift` the package's names), so
  it must have the lost file's text, or a test of it with the same name and an identical body that holds an assertion
  or calls something (`MovedFileCheck`). An empty `measure` block, as in the templates' `testPerformanceExample`, is
  no such call (`WorkingBodies`). Two files that share such a test by chance still read as one that moved. A test that
  the file already declared at base is none, whatever its body was. It is no evidence when a file in no target had the
  same text at base, when it is where a lost file already was, when it is below another `Package.swift`, when a test
  target builds the same text where it did not at base (by a link, D20), or when a target may hold it: it lies under a
  target's root, excluded there or not, or head's manifest is not static and not every target call was read (D25). A
  text that several paths lead to counts once. So a test whose whole target is gone from the manifest reads Dropped when its file stays where it
  was, and Silenced when the file moved out too.
- *The class changed its name or target and stopped being an XCTestCase* (`RenamedClassScan`): a parameterless
  `test*` method with the same name and an identical non-empty body as a test that the class declared. The class has
  no declaration left in its target; the method's type is declared in a test target and is no test class or suite,
  and stands for one class, the one it shares the most such methods with. No such type had the method at base, and
  nothing in the test targets names it at head (a list called `allTests` aside), since a test that became a step of
  another one still runs.

Those files are read for this only: they are not inventoried and give no support items, and one left out at both
revisions with the same text is not read.
Not seen, so Dropped: a file moved out of the package's directory, or renamed as it moved (`A.swift.off`), or whose
every test that calls something was edited or renamed as it moved; one moved to an excluded directory of a target that
is no test target, or anywhere in a package with a target at its root (`path: "."`); a renamed class's tests whose
bodies changed too, and those it inherited; and a class moved to a production or test-support target. A file that an
Xcode project in the package's directory builds now still reads Silenced: the package no longer runs it.

**D7. Trait changes that don't silence the test (D4, E147) make that test Support-affected.**
`traits` holds every trait as display text, silencing ones included, so a changed
`.enabled(if:)` condition or a removed `.disabled` reads Support-affected (cause `trait`).
`traits` also holds the enclosing `#if` clause chain (e.g. `#if os(macOS)`, `#else`), so a
test moved between clauses, or under a changed condition, is Support-affected at least. This is
per test, with cause `trait`, because §6.4 lists traits among support. Suite-level trait
changes count as non-test code in the file and mark the target (D9). A display-name
change is not a change.

**D8. `arguments:` changes are Modified-input.** They are literal inputs to the code
under test. The case delta is annotated statically when the cases are written out: the elements of one
array literal, the pairs of two, or those of `zip(a, b)`, compared one by one by their tokens (amended by E138: it
was the difference of two counts for more than one list). Anything else reads "case delta: not static", three lists
and more than 10,000 pairs too. When the `arguments:` text is unchanged there is no case delta at all (`nil`), static
or not. An edit that only adds cases has the direction `stricter` (E138). An edit of the test's parameters, which give
the values their names and types, is Modified-input too (E149).

**D9. Non-test code in test files is test support (amended by E106: an assertion helper of a suite that only its own tests call, folded at both revisions, is part of their bodies instead).** For each test target, the profile
reports *support items*: every declaration in a test-target file that is not a test
function, an import, or a bare type shell (amended by E146: swapped imports are a cause of their own). That covers helpers, stored properties,
`setUp` / `tearDown`, `init`, file-scope functions and globals, and suite attributes.
If the multiset of support items differs between base and head, every test in the
target is Support-affected, with the changed files as causes (NZ-1 needs the file).
Suite attributes of a suite that exists on only one side (no test of it matched across) are ignored, because
they can only affect that suite's own tests, which are New or Dropped. For the same reason, items declared
inside a test suite (a type, or an extension of one, that holds tests or undiscovered candidates) that has no
declaration at the other revision and no test matched to one there are ignored, and so are `private` /
`fileprivate` items in a file that exists on only one side: no test that exists on both sides can reach them. A
type that holds no tests (a fixture type, or an extension of a production type such as `extension
JSONSerialization`) always counts, since an existing test may call a helper added to it. A file counts as
existing at the other side when it is there by path, or when it holds a test matched to one there (by key or by
identical body, D1, D2) or a non-private item or a folded assertion helper (E106) that is there too, so a
private helper of tests that moved with their file still counts. Comparing the two revisions' keys missed a
moved test whose name another file had gained (ID-3's tie-breaker is decided per revision) and a renamed one,
and hid the helper's change (#39). A private item such a file brings word for word from every file its matched
tests came from (or keeps in every file they went to) is no change: a file moved to another target, or split off
with a copy of its helper, marks nothing. A suite whose tests were matched across a rename, a nesting or a move
(D1, D2) exists at both revisions (`SuiteCounterparts`), so its items and attributes count, each compared with
those of every suite its matched tests came from or went to: a weakened helper in a renamed suite is a change,
and a plain rename is none. So does a suite declared inside a renamed one that was there before, even when none
of its own tests was matched. Before, such suites read as one-sided, which hid the change (#41). In an item of
the suite, its own name and those of the types around it follow the rename, except as a member (`.Old`), in a
string's own words or in a regex. A type that holds no tests, unless it is declared in such a suite, still
always counts, even when it is renamed with the suites in it and nothing else changes: tests that used the old
name may reach another declaration now. A folded assertion helper (E106) counts as held by its suite. An item
gone with a suite, or a private one gone with a file, marks the target its tests went to, not the one they left.
`@Suite`'s display name is left out of the attributes, as a test's is (D7), and a `@Suite` with nothing else is
no item.

The comparison has costs. It marks a target in which nothing that matters changed when: a new suite takes in an
existing test and declares a helper that test's old suite lacked; a suite is split or merged with its helpers
divided; a test that uses no helper moves out of a suite as it is renamed; an item outside the suite, or in
another renamed one, names it; an item names the suite after a `/` or a raw string, or declares something else
of its name, or that name has a space; a new file has its own private helper beside a matched test, or beside a
helper that moved there. So a new test file that holds only tests marks nothing (L1063).

Comparing items misses a test that reaches another, unchanged declaration than it did, because the test moved, or
because the suite that declared its helper moved or was renamed. So a matched test whose text, arguments and traits
are the same, and which nothing else marks, is also compared by what it reaches (`LexicalReach`,
`SupportReachChange`, #42), and that row alone is Support-affected when the texts differ. Its cause is `helper` with
the file of each declaration only the head test reaches or, when there is none, that only the base test did; that
file may be unchanged. Both support scopes do this. `contextMembers` (SW-14) can't tell: it goes by name alone, so
two suites' `ok` are members of every test that says `ok`. Here a name is looked up as Swift does: in the type it is
used in, in each type around it, then at file scope, a `private` declaration only in its own file. The first of these
that declares the name hides the rest, whatever its overloads take: a call that fits only an outer one does not
compile. A type and what it inherits from are one scope (its superclasses, the protocols it adopts and, for an XCTest
class, `XCTestCase`, with the target's extensions of them; an enum's raw type is none of these), so an overload the
suite inherits counts beside its own (#48). One the suite replaces does not: a function with the same labels and
parameter types, or an `override` with the same labels. What a superclass, or an extension of a protocol of the target,
calls is looked up from the test's own suite too, which may declare it. A type's name reaches what the type declares,
without the test suites nested in it and without what extensions declare `private` (a `private extension`'s members
too): those are reached where a declaration in their file uses their name as a member, for a test suite's own extension
beside the suite's name (`Ledger.sample()`, `ledger.isBalanced`) or, in a suite, as a bare name no type around it
declares (`check()` from a `private extension XCTestCase`; a global of that name counts too). An XCTest class's
inheritance clause does not reach everything the target adds to `XCTestCase`, so an unrelated helper there marks
nothing. It does reach what the target adds to any other type from elsewhere, since a library may call that (a
protocol's default), even where the suite replaces it. A type counts as a test suite when it holds tests at either
revision. The suite's setUp, `init` and attributes always count, a stored property only when something reached names it.
So a test that moves out of a suite with traits (`.tags` too) or a conformance the other lacks is marked, as is one
whose helper has another access level there: texts are compared, as they are for items.

Three things count for a test that moved to another target (#48). *A value's member* (`rate().isTen`), when both targets
give the same type one of that name, in extensions of a type neither declares (`Int`), and the texts differ; for a
function, one with the same labels and parameter types. Where the test writes the type (`Account.mock()`,
`Account(1).total`), only that type's members count. Otherwise the value may be of another type with such a member, or
the call of another overload, which marks the row for nothing; a member that one target alone declares is too likely
another type's, and says nothing. *A resource* that the test, or what it reaches, names by literal (`forResource:`, with
or without an extension), when both targets have a file of that name and the contents differ; the cause is `resource`,
with the head's file. *A name nothing in its target declares* (an extension of a type does not declare it), looked up in
the test-support targets that the target depends on (SW-10): among what they give the types its suite inherits from,
which Swift finds when any file of the target imports the module, then at file scope, when the file using the name does;
an `internal` declaration only behind that file's own `@testable import`. A name used only in calls finds the functions
that one of those calls may be of, going by its labels, closures and `await`. When only one side finds a declaration of
the name (for a function, one with the same labels and parameter types), and the other side's target has none of its
own, the one used may be another on both, and it says nothing. A call may still be of another overload that both sides
find, which marks the row for nothing when that one's texts differ. The resources and test-support files
(`SurroundingsReader`) are looked for only when a body is gone from one target and new in another, and test-support
files are read only when the two targets' differ.

Not seen: what a value's member calls in turn; a member that one target alone declares, or that belongs to a type of the
target nothing names; one that a type written at the call has from a protocol or a superclass, or under another name
(`TimeInterval(rate()).isTen` with an `extension Double`: a library's typealias can't be told from a type of its own); a
member that a test-support target gives a type from elsewhere, unless the suite inherits from that type; a test-support
declaration where the other side's name is declared by nothing TD-Review reads, or whose module is imported through another
(`@_exported`) or in part (`import struct`); what a test-support target's helper uses from another one; a resource one
target alone has, one with several different files of its name in a target, or one read by path or by a computed name; a
protocol adopted through a typealias; and a name that another production module declares differently.

**D10. Changed non-Swift files under `Tests/<Target>/`** are `resource/snapshot` and
mark that target Support-affected (cause `resource`).

**D11. Any `Package.swift` change marks every test Support-affected** (cause
`manifest`). This is the over-approximation CL-2 asks for while the declaration diff
(SW-9) is not built: `dump-package` runs the manifest. A `Package.resolved`-only change
is classed `manifest` but marks nothing; dependency versions are EX-10 disclosure, not a
class cause.

**D12. Direction rules** (`assertions_equivalent`, SW-16):
- Assertions are compared as multisets of signatures `(strength, relation, expected
  literals, tolerance, conditional, swallowed, in a known issue)`. For a comparison with an expected literal, the
  *subject* operand text is not part of the signature: renaming a local is structural (CL-3
  acceptance). What the subject is computed from is asked separately (*The compared value*, below). For a relation with no expected literal (`truth`, `false`, `nil`, `not-nil`,
  `throws`, `no-throw`, `identical`, a comparison of two non-literals) the subject *is* the
  oracle, so it joins the signature, with locals compared by **binding pairing**. The profile
  records each local binding with its kind (initializer, for-in, destructured, pattern / catch /
  case, closure parameter, nested function), its *mutations* in source order (each
  assignment's right-hand side, each `inout` pass, and each method call on a `var` local, as
  canonical text; a `var` with none is treated like a `let`), a *pairing
  definition* (canonical initializer with literals masked, then its mutations; `for-in(seq)`;
  `initializer#index`; for a pattern binding, its source: `catch#k`, or the matched value and
  pattern position; for an uninitialised `let`, its single later assignment) and an *inline
  form* (the same with literal values kept). A closure parameter of a closure passed to a call
  carries that call's canonical receiver, name and other arguments (`items.forEach`,
  `zip(a, b).map`, `sut.process(items)`), so a different or narrowed collection is a different
  referent. A mutation is recorded with the assertion uses it precedes. A mutation in a `defer`
  takes effect at the end of the block that holds the `defer`: dropped when that block is the
  test body (it runs after every assertion), otherwise positioned at that block's end. A later
  mutation in a loop body that also holds a use is kept and seen by that use (the next
  iteration reads it; a closure passed to `forEach` counts as a loop body), but only when the
  binding is declared outside that loop; a binding
  declared inside the loop body starts afresh each iteration. Any other mutation after every
  assertion use of the binding is dropped, and moving one from after an assertion to before it
  changes the definition. A `var` whose value at an assertion use is a literal assignment counts
  as that literal for promotion, like a literal `let`. Every use of a local in scope is written
  as a placeholder; scope is lexical, shadowing is respected, a name in its own initializer is
  not a use, uses inside assertion messages do not count, and a callee resolves to a local
  closure or nested function when one of that name is in scope (member names never do); a
  nested function's definition is its canonical signature and body, and its parameters are
  identified by nesting depth and position like closure parameters, so renaming one is
  structural. Closure parameters are identified by nesting depth and position,
  so `x` and `y` of nested closures differ while a named parameter and `$0` of the same
  closure are equal; an inlined form is shifted by the closures between the use and the text
  root, so an extracted inner closure never collides with an enclosing one. Subjects keep literal values; tuple indexes (`.0`) are member names, not
  literals. The comparator pairs base and head bindings one to one, first by name (an
  equal pairing definition first, then declaration order; a re-pointed name pairs by value,
  below) when their kinds are compatible (initializer and destructured pair with
  each other; for-in only with for-in; pattern only with pattern; nested function only with
  nested function) and, when either has mutations, their pairing definitions are equal; then
  by identical pairing definition. A paired binding compares as the same value whatever its
  initializer became, unless the pair is split (below); an unpaired binding is inlined as its
  inline form (recursively, depth
  ≤ 3; without parentheses when it fills a whole operand or argument, or is a postfix chain),
  and an unpaired binding without one compares as a marked spelling (carrying its kind group)
  that never equals a non-local name or a binding it could not have paired with. A local whose
  inline form is a single literal counts as that literal (an expected value) at every use that
  is a whole comparison operand of an assertion, paired or not, decided per use and the same way
  on both sides, and its initializer literal is then not an input; so `let minimum = 5` →
  `let minimum = 1` in `#expect(count >= minimum)` is `changed`, and adding `print(n)`
  elsewhere changes nothing. A truth or `false` assertion (`#expect(ok)`, `#expect(!ok)`,
  `XCTAssertFalse(ok)`) whose whole subject is a local standing for a comparison (initialised
  with one, or an uninitialised `let` assigned one) reads as that comparison, negated for
  `false`, paired or not. Tolerances (`accuracy:`) go through the
  same placeholders, pairing and promotion. So renaming a local, inserting an unrelated local,
  extracting or inlining a local (including an expected literal), and renaming a helper inside
  a local's initializer (told from calling another one, below) are structural, while asserting
  on a different variable, a different tuple element, a reassigned value, a fabricated error,
  or a local stub of the called function
  is `changed`, and `#expect(issues.isEmpty)` → `#expect(issues.contains { … })` is `changed`.
  The same placeholders apply inside string interpolations, in subjects, expected values and
  input literals alike.
- **A name is re-pointed** (#38) when its head binding has the value (the inline form, with every local inlined)
  that a base local of another name had and no longer has: a head binding keeps the value of one base binding of
  its name at most, those in the same order and place first, so an unchanged block doesn't stand for another
  block that uses the same names. Swapped initializers, a value taken over from a local that is gone, and a
  rename chain `a, b` → `b, c` all are. The bindings with one value then pair, not those with one name. So an
  assertion on the re-pointed name is `changed`, and names that move together with their values are structural.
  A comparison with an expected literal, whose subject is otherwise no part of the signature, also carries what
  the re-pointed locals of its subject stand for. Two whose rewritten subjects are equal still match when only one
  has such a local: `lint(s) == e` and `result == e`, where a new local for `lint(s)` took over the name. It is decided from all the bindings at once, so declaration
  order does not matter. When the old values moved on too (back round to the name, or to a name the base lacks),
  that is enough. When they are gone, nothing is re-pointed if the two definitions differ only in literals
  (`make(1)`, `make(2)` → `make(2)`, `make(3)` is an input change), if the new value is a single literal, or if
  one value is computed from the other (`let raw = load()`, `let value = unwrap(raw)` → `let value = load()`
  drops a step). Two single literals (D13 reads those), pattern bindings, nested functions and closure parameters are
  never re-pointed. Bindings of one name pair by equal definition before declaration order, so reordering blocks that
  share a name is structural.
- **A name is computed by another function** (#48) when its binding pairs by name, but its value, read through the
  locals it is computed from, no longer names a function, member or type that it named, and now names another, and
  each of them the package declares was there all along: the old ones are still declared at head, the new ones already
  were at base. `validate(s)` → `lint(s)` is then another value, so the pair is split and an assertion on the local is
  `changed`, as on a re-pointed name. Anything less reads as a renamed helper, which is structural: the old name is
  gone, the new one is new, a call is only added or only dropped, or the package declares none of the old names or
  none of the new ones (a dependency's or the standard library's proves nothing). No types are resolved, so "still
  there" is strict: a name must keep every declaration it had in each type (or outside any) and of each kind, so that
  `Checker.validate` → `Checker.lint` stays a rename when `Form` has a `validate` of its own. Only a declaration the
  use can mean counts: a call is of a function, a case with values or a type, with the call's argument labels (any may
  be left out); a name after a dot is a member's, of that type when a type is written before the dot, and of test code
  after `Self.`; a name without one is declared at file scope or in test code; and nothing `private` in production is
  meant. A constructor (`User(…)`, `User.init(…)`) or an enum case with values, and a function whose declared return
  type is its type, make the same thing. The type counts too when it is optional, `Self`, in a tuple, an array's
  element or a dictionary's value. So `User(name: "ann")` → `makeUser(name: "ann")`, `[User(name: "ann")]` →
  `makeUsers()` and the reverse keep the pair: only what else was replaced counts (`validate(User())` →
  `lint(makeUser())`). The package's production, test-support and test files are read only when some pair names other
  things on both sides. Literals are masked, and nested functions, closure parameters and mutated locals are left as
  they were.
- **The compared value is computed from something else** (#119). `#expect(f(a) > 0)` → `#expect(g(a) > 0)` and
  `#expect(f(a) > 0)` → `#expect(f(b) > 0)` read structural, as the subject is not in the signature. Now, when two
  comparisons with an expected literal and one signature have different subjects, TD-Review asks for two things, and
  either makes the pair `changed`, with the reason `compared value uses g instead of f`:
  - *Another function, member or type,* by the rule for a local (above), read from the subject and through its locals. A
    property of the suite or a global that is named without a receiver, or after `self.`, counts too (`f(opening)` →
    `f(closing)`), asked apart from the functions, so that one that is new doesn't hide another function. A parameter of
    the test in either version is none of them, so a renamed one is the same.
  - *Another variable.* The two subjects are one expression but for their variables, and each variable is in both
    versions of the test: a paired local, or a parameter of the test that has the name in both. A local that only holds
    another variable, or takes it out of an optional (`try #require(a)`, `try XCTUnwrap(a)`, `a!`), is that variable, and
    so is one whose value is the same expression without a call (`book.first`); each call may give another value
    (`gen.next()`). Two locals of one name are one variable. Where neither name is in both versions they are renamed.

  Of the assertions with one signature, those with one subject match first, then those that name the same things, then as
  many as can be paired without a finding, so order doesn't matter. In a pair that differs otherwise too it is asked only
  when the rest is `stricter`: `validate(s).count >= 1` → `lint(s).count == 1` is `changed`. With more than two names on a side the reason is `compared value comes from other code`.
  A local of one name whose value is one expression of other variables (`let r = f(a)` → `let r = f(b)`), or that names
  another property or global, is split like one computed by another function, so an assertion on it is `changed`.
  Another literal, `.member` or `Type.member` stays an input (D13).
- **A local computed from re-pointed ones** (#48) is followed, through any number of locals: when its value mentions
  re-pointed locals (or split pairs) at both revisions and, once those are paired by value, not the same ones in the
  same order, its pair is split too. So with `a` and `b` swapped, `merge(a, b)` is `changed` and `merge(b, a)`
  structural. Input literals (D13) read a split pair as one local.
- Known limit: moving a test from one helper to another that does the same (`makeUser()` → `User.sample()`, both there
  before) reads `changed`; so does moving between a constructor and a helper that is not declared to return that type
  (a protocol or `some` one, a type alias, a `Set<User>` or a `Result` of it) or a property (`fixture.user`); and so
  does a dependency's renamed member when types of the package happen to declare both names, unchanged and with those
  labels, or a renamed label of a tuple or member of a type declared in a test. So do the operands of `+` the other way
  round (`a + b` → `b + a`), which for strings is another value. The reverse reads structural: a constructor or a case replaced by a function that returns the type but does
  more than make one (`Report(s)` → `audit(s)`); another function called in the same pull request that adds it, or
  that removes or renames any declaration of the old name, or its type; a static function called on a subclass or
  declared in a protocol's extension (`Checker.lint(s)`); a function called through its module's name
  (`Ledger.lint(s)`) or with several arguments for one variadic parameter; a function named without a call
  (`map(validate)`), called with explicit generic arguments (`load<Int>()`), or of a type D13 reads as a literal
  (`Config.old`, an input change); a variable that is new to the test, or that only one version has; another variable
  where the expression changed too (`f(a).count` → `f(b).total`), unless a name in it tells; another local of the same name, in another block; a local or a parameter replaced by a
  property or a global, or the reverse; the same names the other way round (`f(s) - g(s)` → `g(s) - f(s)`); another
  element of a tuple compared with a literal (`p.0 == 1` → `p.1 == 1`); two mutated locals that nothing else reads; and,
  in a comparison with an
  expected literal, a use of one local after other mutations than before.
- Expected literals are canonical: trailing commas dropped in array and dictionary literals,
  integer and float literals compared by value (`1_000` = `1000`, `0xFF` = `255`,
  `5` = `5.0`), string
  literals by content (raw `#"…"#` delimiters ignored), `"a" + "b"` of string literals is one
  literal, and `Type.member` with a capitalised base counts as a literal like `.member`.
- Orientation is canonical: a literal on the left of an ordering relation is mirrored
  (`5 < x` is `x > 5`), so swapping operands shows as a relation change.
- Unpaired removed assertions → `looser`; unpaired added → `stricter`. Removed and added
  together are paired and compared pair by pair: first those with one subject, then those whose subjects name the same
  things, then those with one signature, and the rest in source order (#119). With an opaque one among them it is source
  order for all, as a check may have moved into it (E139).
- A pair: `#require` → `#expect` is `looser`, the reverse `stricter`. A larger numeric
  tolerance is `looser`, smaller `stricter`, a non-numeric change `changed`. Relation
  changes: `==` → `<=`/`>=` and `<` → `<=` / `>` → `>=` are `looser`, the reverses
  `stricter`; anything else (including a changed expected literal) is `changed`.
- Conditions are counted, not flagged: an assertion's *condition depth* is the number of
  enclosing conditions (below) between it and the test body. A deeper assertion is `looser`, a
  shallower one `stricter`, so adding an `if` inside a loop is `looser`. Equivalent spellings
  count the same. A *clause* is one condition element, split further at top-level `&&` (also
  inside parentheses), in `if`, `guard`, `while`, `for … where` and `case … where` alike; so
  `if a, b`, `if a && b`, `if (a && b)` and nested `if`s all count two. An `if` body counts its
  clauses; an `else` always counts one (so `else { if b }` and `else if b` both count two, and
  narrowing `else` to `else if b` is `looser`). In a `switch`, the k-th case (from 1) counts k,
  plus one for a `where`, and `default` counts the number of cases before it, matching the
  equivalent `if` / `else if` / `else` chain. A `guard … else { continue }` or an `if c {
  continue }` (or `break`; with or without an `else`) counts its clauses for every later
  statement of its block, so it matches `for … where`. A `guard … else { return }` is an early
  exit (below), not depth. An assertion that
  becomes swallowed is `looser`; the reverse is `stricter`. So is one that moves into the body of a `withKnownIssue` or
  out of it (E127): a failure there doesn't fail the test, and moving it into one that is there adds no silence marker
  (D4).
  An `#if` clause counts as a condition, like `if`, and so does a `for … where` clause. So does
  code that may never run: a `for` / `while` loop body (`repeat` runs at least once), a closure
  body unless the closure is an argument of the assertion itself or of a helper that always
  runs it (`withKnownIssue`, `propertyCheck`, `confirmation`, `measure`,
  `XCTContext.runActivity`, `autoreleasepool`), and a nested function body. `defer` always runs
  and is not a condition.
- `arguments:` collections and opaque assertion text are canonicalised the same way, so a
  trailing comma or `1_000` → `1000` is no change.
- More `try?` outside assertions, or more early exits before the last assertion, is
  `looser` (SW-16a); fewer is `stricter`. A `try?` inside a `defer` is cleanup, not counted.
- All directions combined: none → equivalent; any `unknown` → `unknown`; otherwise only looser →
  `looser`; only stricter → `stricter`; any `changed`, or looser together with stricter → `changed`. `stricter` beside
  a list of cases that lost one, or that can't be compared, → `changed` (E138).
- Unrecognised assertion-like calls (a name starting with `assert`, `expect`, `verify`, or
  `check` that is not a known form) are opaque: any change to their text is `unknown`. A body
  with syntax errors on either side is `unknown`. `unknown` means assertive (CL-3).
- A statement that calls a function of the test target that holds an assertion (`priceIs(total(a), 150)`) is compared
  like an opaque one, by its text with locals as placeholders, but an added one gives no direction (E139).
- A `catch` that records the failure (`Issue.record`, `XCTFail`, an assertion, or a
  `throw`) is not swallowing. `try #require(try? f())` is the safe form from SW-1, so
  `try?` inside an assertion's own arguments is not counted.

**D13. Input literals** are the literal tokens of the body in source order, except
expected-value operands and message arguments of assertions. Implicit-member (`.small`) and
capitalised `Type.member` expressions count as input literals too, and literals are
canonicalised as in D12. The callee of a call (`.make(…)`, `.forTesting(in:)`) is not an input
literal; its literal arguments are. If assertions are
equivalent and the input literal list differs, the row is Modified-input. So it is when the list is the same but a
kept name has another value (#48): `let a = 1, b = 2` → `let b = 1, c = 2` with `load(b)` left as it was. A name
bound once at each revision, to a single literal that differs, asks the question; the literals that the uses of
literal locals read as inputs, in source order (neither in assertion messages nor as expected values), answer it.
When neither list is the other with some left out, the row is Modified-input. Otherwise TD-Review takes the uses to have
moved with their values, or one to have been added, dropped or written out: the locals pair by value (D12) if every
such name's old value is now another name's and its new one was another's, and by name if not. So a use that stayed
is missed when an added use reads the value it had: `load(b)` → `load(b); save(c)` in the example reads structural.
A name that several blocks bind is not asked about. When the assertions only got stricter, an input that is swapped
makes the direction `changed` (E148). In M1, a property test's `count:` is an input literal, so a
trial-count change is Modified-input and never structural. That matches the PRD's recommendation until SW-16b
exists.

**D14. Link and class spellings.** JSON class values are the existing kebab-case raw
values (`modified-assertive`, matching CM-9's wording; `dropped` matches A.5). The split
link type is `possible-split`.

**D15. `config-dependent`** is set when the test declaration sits inside `#if`, its body
contains `#if`, or it has an `@available` attribute. The evaluated condition per arm
is CL-6 (P1).

**D16. `randomised-inputs`** is set when the body calls `propertyCheck(`. Each call's
`count:` integer literal is recorded as a trial budget (`nil` when absent or not a
literal). SwiftPropertyLaws sampling detection waits until its call shape is pinned
down; meanwhile, when a test body calls a `check…PropertyLaws(` function, the header says
those checks are not recognised as randomised.

**D17. `td-review classify` and a dirty tree.** Classification reads committed trees only
(`git ls-tree`, `git cat-file`), so it never touches the checkout (NFR-4). When `--head` is
left at its default (`HEAD`) and tracked files have uncommitted changes, it exits 2 and
names them (IN-3): the user would otherwise expect their edits to be included.
`--include-worktree` is not built. An explicit `--head` skips the check.

**D18. Unclassified paths** (`other`) produce one warning line listing them, not one
warning per path.

**D19. Package layout from a syntactic read of `Package.swift`.** The manifest is parsed with
SwiftSyntax, never run (NFR-8). When every `.target` / `.testTarget` / `.executableTarget` /
`.macro` / `.plugin` call uses string literals for `name:`, `path:`, `exclude:` and
`dependencies:` entries, the layout comes from the manifest: each target's root is its `path:`
or the conventional `Sources/<name>` / `Tests/<name>` (also `Source`, `src`, `srcs`), or all of
`Sources/` or `Tests/` for a lone target without such a folder (D26); files
under an `exclude:` path belong to no target (class `other`, never inventoried); a test
target's Swift files are inventoried with the target's name as module. **SW-10:** a regular
target that one or more test targets depend on, and no non-test target does, is test-support;
its paths are `test-support`, and their `dependentTestModules` are every test target that
depends on it directly or through other test-support targets. A target named in a product's
`targets:`, or depended on by an executable target, has a non-test dependent. When the
manifest has no `products:` and no executable target depends on the candidates, the code
under test cannot be told apart from helpers, so SW-10 is not inferred, and a disclosure
says so; the same when `products:` is not static (including any `.products` member
access).
Paths under an `exclude:` entry inside a test target's root, and paths under its `resources:`
rules (`.copy` / `.process` with a string literal; any other form is not static), are
`resource/snapshot` of that test target: never inventoried, but a change marks the target
(D10). Excluded paths outside any test target are `other`.
The manifest is the one SwiftPM would select for Swift 6.4 (the supported toolchain, §12.8):
`Package@swift-6.4.0.swift`, `Package@swift-6.4.swift` or `Package@swift-6.swift` if present, else
the highest `Package@swift-<version>.swift` with version ≤ 6.4 when its tools version is above
`Package.swift`'s or `Package.swift`'s is unsupported (E84), else `Package.swift`; the
disclosure names the file read. Both revisions' layout disclosures are shown; when they
differ each is prefixed `base:` / `head:`. Anything not static (variables,
loops, `sources:`, conditionals in the targets array) falls back to the convention for the
whole package, with a disclosure (a file SwiftPM would not build by its path alone reads `other`
there, E99); a loop that only changes build settings and a top-level
`package.targets.append` of static target calls are static (E85). The base layout reads base paths; the head layout reads
head paths; a changed path is classified with the head layout unless it was deleted.

**D20. Symlinks in the tree** (mode `120000`) are resolved within the same tree, relative to
the link's directory, up to 8 hops. A resolved link reads as its target's content under the
link's path; a link to a directory contributes every file under that directory, under the
link's path (cycles guarded). An unresolvable link is skipped with one warning listing such paths.

A test or test-support target that reaches one directory by several paths (`Tests/T/Link -> Sub`, or two links to
one directory outside it) has each of its Swift files once: SwiftPM takes each real directory of a target once, so
listing the file per path gave each test two rows and read its XCTest results INFRA (#48). Which path SwiftPM uses is
the one the file system lists last, which the tree can't tell, so the file goes by a name that depends on the tree
alone: its real path when the target compiles it there, else the smallest path at which it does. A path both revisions
compile comes before either, so a commit that adds, removes or turns round such a link moves no file and changes no
test, as long as the target compiles the files at both revisions and leaves none of their paths out. Two paths are one
file when their real directory and file name are the same: a link to a *file* is compiled as a file of its own, and
keeps its row. Two targets that reach one directory each compile it, and each has its tests.

- The inventory and support items use the name, and so do changed paths and support causes for the paths the target
  compiles, so an edit to `Sub/H.swift` is one changed path and one cause. A commit that only adds a compiled link to
  files the target already compiles therefore lists no changed Swift path; the header says that such a file's tests and
  helpers are listed once, for the revision (`base:` / `head:`) that has one. The partitions (IN-2) still hash every
  path, and the arms are written with the links themselves (E13, SW-8).
- A path the target excludes or takes as a resource (`exclude: ["Sub"]`) never names a file that another path compiles. The
  link then brings the files into the target: a commit that adds `Link -> Sub` lists `Link/A.swift` as added and its tests
  as New, one that removes it lists it as deleted and they are Dropped (Silenced if it also edits the file, D6), and
  pointing it at another such directory edits it.
- Changed paths come from comparing every path at both revisions. One is left out only when each revision that has it
  compiles it under another name, so an untouched file is never added or deleted because its name changed. An excluded or
  resource path that changed is always listed and marks the target as any resource does, since a test can read the file by
  it. With `exclude: ["Data"]`, adding, removing or repointing the link `Data -> Sub` therefore lists the files under
  `Data/`. An edit to a file that the target reaches both ways is listed at both paths, whichever of them it compiles.
- `td-review pr` reads any of the paths in a runner's or compiler's location as the name (`LinkedFileNames`, E90). A log's
  own text keeps the path the tool printed.
- Every rule that reads more of a revision than the test targets' own files reads the names too (`PackageSwiftFiles`):
  a moved test's test-support helpers (D9), renamed helpers (D12), superclasses (D21) and files that left their target
  (D6). So a link that appears beside a helper makes it neither new nor declared twice. A moved test's resources (D9)
  are looked for by every path. For D12 production files with one text count once too. D25's header line leaves out a file that its target compiles by another path.
- Files that are not Swift keep every path, since a test can read them by any, and so do production files: a change
  behind a link inside a production target is still listed, and gives hunks, once per path.

**D21. XCTest classes across files.** A module-wide pass collects class declarations,
superclasses and extensions in each test target. A class is an XCTest class when its superclass
chain inside the target reaches `XCTestCase`, or when its superclass is not declared in the
target and the class declares at least one `test*` method (an assumption, reported as a
snapshot note with a count). Classification checks that assumption in the package's other targets where a row depends
on it (#48, `OutsideSuperclassScan`): when the class was an XCTest class at the other revision for another reason or
through another superclass; when it is new and an XCTest class is gone; and when a changed file of a target its file
imports, another test target included, contains the superclass's name or `XCTestCase`. The superclass is looked up in
the package's targets that the file naming it imports (`PackageTypeLookup`), and so is each class above it. Only a
declaration that the file can see counts (`DeclarationAccess`): a `package`, `public` or `open` one, or an `internal` one
when the file imports the target with `@testable` only; without a modifier it has that of the extension it is a member
of, and the types around it must be seen too. An `internal` type may share its name with the class of another module
that the file does mean. So may one that a scoped import hides, so the assumption stands too when the file has a
scoped import of the superclass's name (even `import class Support.Fixture` for that very class), or any from the
target that declares it (`import func Support.total`). When the superclass is declared there and every chain ends in a
class with no superclass, a protocol or `NSObject`, the class is no test class, so a test it had reads Silenced (D6). The assumption stands when nothing imported declares the name,
when two such targets disagree, when an `#if` clause may make it a test class, and when a chain leaves the package or
a module on it is imported only through another (`@_exported`). A superclass is looked up at both revisions, so
another class that names it reads the same at both. When a class is found to be no test class at one revision only and
its own file is the same at both, the tests it had are no support declarations there (`LookedUpClassItems`): the
target's other tests get no cause from the unchanged file, neither as support items nor as something they reach (D9).
The note counts the classes that are still assumed, one whose superclass turned out to be an XCTestCase included.
Elsewhere, and in `td-review inventory`, which reads the test targets only, the assumption is not checked. `NSObject` and
the common standard library protocols are known not to be `XCTestCase`; a class or typealias that `#if` clauses declare several times is judged by a
declaration that may make it a test class, if there is one. `test*` methods in extensions of an XCTest
class are tests, if XCTest runs them (E130).
Inherited `test*` methods give one identity per concrete subclass (SW-7), with the
subclass's suite path and the ancestor's body.

**D22. Non-UTF-8 paths** are spelled with git-style octal escapes of the invalid bytes (so two
such paths never collide), classed `other`, never inventoried, and listed in one warning.
Text output C-quotes any path, key or warning containing a control character, `"`, `\`, or a
bidirectional control (U+200E, U+200F, U+202A–U+202E, U+2066–U+2069).

**D23. A package path with no `Package.swift`** at either revision is a usage error (exit 2).

**D24. Text report layout.** Rows are listed by class, most reviewable first: silenced,
dropped, modified-assertive, modified-input, modified-structural, new, then support-affected.
Support-affected rows are collapsed to one line per test target with the count and a summary
of causes, followed once by that target's cause list; `--all` lists them individually, and
unchanged rows too. The IN-6 warning gives the count and the first three paths in text (the
full list stays in the JSON). When base and head are the same commit, a warning says so (with a
hint to pass `--base` when the base was the default merge-base). Given revisions show as
`given: <rev>`. A bad
`--base` / `--head` names the option. JSON always carries every row; `--all` affects text only.

**D25. The convention fallback keeps the target calls a non-static manifest spells with literals (IN-6,
D19, SW-10; amends D19).** On Grafluent at 530f277 (#18's probe, `Probes/ShrinkProbe/RealPackages`) the
manifest is not static (`exclude:` calls a function, the targets array is filtered on the environment), so
D19 mapped `Tests/<Dir>/**` to module `<Dir>`. The event stream names a test by the module that built it
(`Module.Suite/name()/File.swift:line:col`, SW-2), and the inventory key by the layout's module, so the 321
tests under `Tests/<Module>Tests/Performance`, which the manifest declares as `<Module>PerformanceTests`
with that literal `path:` (the outer target excluding `Performance`), had rows keyed `<Module>Tests.…` that
no result matched: NOT-RUN at both arms, and each result read "no inventory entry … failure site read as
outside" (`FailureSiteLocator`, NO-3). `Tests/Catalogs`, data and snippets no target builds, gave 152 more
rows nothing could run. The fallback cannot know the targets in general, but these calls say it with
literals, and reading them is still a syntactic read (NFR-8).
- *What is read* (`LiteralTargetRoots`, `LiteralTargetCallFinder`). Every target call in the manifest
  (`.target`, `.testTarget`, `.executableTarget`, `.macro`, `.plugin`, `.systemLibrary`, `.binaryTarget`,
  bare or `Target.`-qualified), wherever it sits, except inside a `dependencies:`, `plugins:` or
  `products:` argument, where `.target(name:)` is a dependency, `.plugin(name:package:)` a plugin usage and
  `.plugin(name:targets:)` a product. A call whose `name:` is a string literal and whose `path:` is one or
  absent has a root, as D19 computes it (a pathless target in the first predefined directory that exists).
  The read is *complete* when every call is such a call, no factory name is used other than as a call's
  callee (`let make = Target.testTarget`), and at least one `.testTarget` call was read: a manifest with none
  (`targets: makeTargets()` with the calls out of sight, or no test target at all) is left to the convention. Nothing is read, and the convention is D19's, when the manifest
  has a syntax error, no `Package(...)` call, declares a function or member named after a factory
  (`ManifestDeclarations`), or writes a `.name` or `.path` member (`t.path = …`, `t.name += …`, `&t.path`).
- *What it changes.* A path under the root of a read `.testTarget` that is `Tests` or lies under it
  belongs to that test target, the longest root winning: its Swift files are `test` with that module, any
  other file `resource/snapshot` (D10). SwiftPM refuses overlapping target sources, so in a package that
  builds, a nested root is excluded from the outer one. When the read is complete, a path under `Tests/`
  that no read root of any kind holds belongs to no target: `other`, never inventoried. Everything else
  keeps the convention: `Tests/<Dir>/` is test target `<Dir>`; computed paths and lists, other targets'
  `exclude:` and SW-10 stay unread, so a literal non-test root under `Tests/` (Grafluent's `GrafluentTestSupport`
  `.target`) still reads as D19's convention reads it, and a literal test root outside `Tests/` is left to
  the convention's production rules (E99), which this decision does not touch.
- *The header.* Beside D19's fallback line, `except: test targets whose path: is a string literal in
  <manifest> keep it: A, B, C and N more (D25)` when a read test root other than `Tests/<Name>` holds a
  file, and `files under Tests/ that no target in <manifest> can hold read other: Tests/Catalogs, … (D25)`
  naming the first-level directories with a file read `other` that the convention would have made a test
  target's. Both lists are sorted and give the first three, then the count. So does a third line,
  `except: Swift files that a literal exclude: or resources: in <manifest> takes out of their test target are not
  inventoried: … (D25)`, when there is such a file that the target does not compile by another path (D20).
- *What a target leaves out* (#48). In a complete read, a Swift file that a read test target's `exclude:` or
  `resources:` names is `resource/snapshot` of that target, as D19 has it: not inventoried, and a test whose file is
  newly excluded reads Silenced (D6). Only a literal list counts (for `resources:`, D19's forms), and an entry for
  the target's root itself is ignored. No list of a target is used when one of the two is computed, even in part,
  when two calls with its name have different lists, or when the manifest uses an `.exclude` or `.resources`
  member. Nor is one used for a file that another read target's root holds too, the same directory or one above or
  below: `AT` and `BT` can share `Tests/`, each excluding the other's file, and so can the two branches of an `#if`.
  Such a file stays a test file of the target it is read in, even when all of them exclude it. An incomplete read uses
  no list, since the call it could not read may build the file.
- *One layout.* `PackageTargets` (the overlay, E86's per-target gates, repair rounds) takes the fallback's
  test targets from the classification, each at its read root or `Tests/<Name>`, so a repair round builds
  `--target` of a target the package declares. E86's `target-missing` for a `Tests/<T>` at one revision
  only still holds where the read is incomplete (test targets named from a list); under a complete read an
  undeclared `<T>` reads `other` at both revisions and gates nothing, as SwiftPM would build it at neither.
  E91's notion of static is unchanged: the targets are not
  D19's, and a changed non-static manifest still gates every hybrid cell package-level.
- *Limits.* A call in an untaken `#if` or `if` branch, or one the manifest filters out at run time
  (Grafluent's `targets.filter`, which removes nothing with the variable unset), is still read, so its
  files take its module and its rows read NOT-RUN, as every nested target's did before. A file an outer
  test target excludes with a computed list, and that no nested call holds, stays the outer module's. So does one
  that a literal list excludes when another target's root holds it as well. A manifest that builds can
  import only `PackageDescription` and `Foundation`, so every target it declares is spelled by a factory
  call in its own text; a complete read that still misses one would read its directory `other`, and the
  second header line names it.
- *Grafluent at 530f277* (its manifest and tree read statically, nothing built). The read is complete; the
  36 `<Module>PerformanceTests` targets take their own modules (all 68 files under their roots), the 256
  files of `Tests/Catalogs` read `other`, and the other test targets are unchanged: 89 test modules, as
  `PackageTargets` gives them too.
- *tuning-1, re-screened at b36ac47.* Only stephencelis/SQLite.swift changes (#1319, #1354, #1377; its
  manifests pass the targets as variables, `targets + testTargets` or `[target, testTarget]`, so they fall
  back).
  `SQLiteTests`, its one `.testTarget` call, is its only test target, where the convention also counted
  `Tests/SPM` (a separate package), `Tests/Carthage` and `Tests/Tuist`: 1 test target at each side, not 2
  or 3. #1377 loses one `support-affected` row (500 to 499), the Tuist project's `SQLiteTestTests.swift`,
  which SwiftPM never builds. No other PR's screen changes.

**D26. A lone target takes the whole of `Sources/` or `Tests/` (IN-6, D19, SW-8; amends D19, D25).** A package
can keep its files directly in `Sources/` and `Tests/`, with no `<Target>` folder and no `path:`. SwiftPM builds
and tests it; D19 rooted the targets at `Sources/<Target>` and `Tests/<Target>`, so every file read `other` and no
test was found, with only the IN-6 warning to show it. TD-Review now follows SwiftPM's rule.
- *The rule* is `findPath(for:)` in SwiftPM's `PackageBuilder.swift` (release/6.4.x), for a target without `path:`:
  1. The predefined directory is the first that exists: `Sources`, `Source`, `src`, `srcs`; for test targets `Tests`,
     then those four; `Plugins` for plugins.
  2. If the directory has an entry with the target's name (compared by case), the root is that entry.
  3. Otherwise, from tools version 5.9, the root is the whole directory when the target is the only one of its group
     in the manifest. The groups are test targets, plugins, and all the others together. Targets with a `path:` and
     binary targets count.
  4. Otherwise, on a file system that ignores case, a folder whose name differs from the target's only by case is the
     root, with a warning. In any other package SwiftPM stops. The target keeps D19's root, which holds no file, so
     its files read `other` as before.
  `swift package describe` (Swift 6.4.4) gave these roots, or refused, on twelve small packages;
  `LayoutWholeDirectoryTests` has their layouts.
- *Entries TD-Review lists no file of.* A submodule, or a symbolic link TD-Review does not follow (D20), counts in step 2, as
  SwiftPM sees it in the directory. A `Tests` that is a submodule counts in step 1.
- *What follows.* A subfolder with any other name is inside the target: `Tests/Unit/T.swift` is a test of `KitTests`.
  The hybrid swaps the whole of `Tests/` (SW-8).
- *Tests that move.* The root comes from the tree, so a PR that moves the tests between `Tests/` and `Tests/KitTests/`
  changes it with the same manifest. The hybrid then swaps all of `Tests/`, and SwiftPM finds the root the test
  revision has. Any other change of root is still gated (SW-9, `root`).
- *Targets inside one another.* A test root inside a production root is no overlap (EX-3) when that target excludes
  it: `Sources/KitTests` beside a `Kit` that takes `Sources/` is swapped alone. A production target inside `Tests/`
  still gates the hybrid cells (`overlay`), and repair (EX-4) does not empty its files, so a head that breaks it reads
  as a failed head build (E100).
- *Test targets in a source directory.* With no `Tests/`, SwiftPM looks for a test target in `Sources/`, and a lone
  one takes all of it. It keeps D19's root instead when it would share source files with another target, which SwiftPM
  refuses, so sources never read as tests; and when another target has the same root. A system library compiles
  nothing, so beside one the test target takes the directory.
- *Manifests that are not static.* The rule needs the number of targets, so it applies only to a complete read
  (D25). One name in both branches of an `#if` is one target; two names are two, and the convention stays. It stays
  too when a call gives the same name a literal `path:`, or when a literal `path:` puts another target in the
  directory; the header then says `files under Tests/ whose target TD-Review cannot tell from Package.swift read other: …
  (D26)` in place of D25's line. The lone test target takes `Tests/`, which the header says (`except: KitTests, the only test target in
  Package.swift, has no directory of its own in Tests/, so every file there is its (D26)`). The lone source target
  gives its name to the files of the directory, which already read `production`; before, a file directly in it had no
  module, and one in `Sources/Models/` had the module `Models`.
- *`td-review inventory`* (ID-1) read each folder of `Tests/` as a target and never the manifest. It now finds the test
  targets as classification does (`PackageCheckout`): D19's manifest and `path:` / `exclude:` / `resources:`, D25's
  fallback, this rule, and D20's links. It reads the files on disk, committed or not, so it differs in three ways:
  - an empty folder counts in steps 1 and 2, as SwiftPM has it; no commit can hold one;
  - hidden files and folders are left out, as SwiftPM leaves them out (a `path:` below a hidden folder is read);
  - a link may lead out of the package.

  The layout's lines (`note:`) and what was left out (`warning:`: links not followed, files that are not UTF-8) go to
  standard error, so the JSON stays the entries alone. A directory without `Package.swift` is still read by folder; one
  without `Tests/` either is an error (exit 2), and so is a folder a test target may use that can't be read.
- *Limits.* Two targets that both take `Sources/`, each excluding the other's files, build in SwiftPM; TD-Review reads
  the test files there as `other`. Names are compared by case, as on Linux, so a folder `Tests/kitTests` that SwiftPM
  accepts on macOS (step 4), or `tests/` for `Tests/`, reads `other`, as before this decision. Folders that link to
  one another are read by every path of up to eight links (D20), so seven that all link to each other take minutes.
- *tuning-1* keeps its records, made before this decision. A new screen would change Ramiz69/CameraButton #1 and #2,
  whose `Sources/*.swift` files now read `production` (`td-review classify` on both).
