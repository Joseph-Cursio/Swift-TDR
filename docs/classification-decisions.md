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
| Paths | Every changed path gets an IN-6 class from a syntactic read of `Package.swift`, else by SwiftPM convention (D19); under the convention, a file SwiftPM would not build is other (E99 in execution-decisions.md), and a non-static manifest's literal target calls keep their roots (D25) | `swift package describe` (runs the manifest, so untrusted, NFR-8) |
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
`#if DEBUG` to `#if false` is Silenced). For an inherited XCTest identity (D21) the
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
start with `test`, and functions without `@Test` inside a type that has `@Test` members
or an `@Suite` attribute. An unmatched base test becomes Silenced (marker
`no-longer-discoverable`) when a candidate in the same module and suite path either has
an identical non-empty body or a related name, and the candidate is not already present
unchanged (same key and body hash) among the base revision's undiscovered candidates: the same name; the base name without its
`test` prefix, ignoring case; or a name containing the base name, ignoring case (e.g.
`DISABLED_testFoo`, `xtestFoo`). Matching order: same key, then identical body among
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
  the file already declared at base is none, whatever its body was. It is no evidence when it had the same text at
  base, when it is where a lost file already was, when it is below another `Package.swift`, or when a target may hold
  it: it lies under a target's root, excluded there or not, or head's manifest is not static and not every target call
  was read (D25). So a test whose whole target is gone from the manifest reads Dropped when its file stays where it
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

**D7. Trait changes that don't add a silence marker make that test Support-affected.**
`traits` holds every trait as display text, silencing ones included, so a changed
`.enabled(if:)` condition or a removed `.disabled` reads Support-affected (cause `trait`).
`traits` also holds the enclosing `#if` clause chain (e.g. `#if os(macOS)`, `#else`), so a
test moved between clauses, or under a changed condition, is Support-affected at least. This is
per test, with cause `trait`, because §6.4 lists traits among support. Suite-level trait
changes count as non-test code in the file and mark the target (D9). A display-name
change is not a change.

**D8. `arguments:` changes are Modified-input.** They are literal inputs to the code
under test. The case delta is annotated statically when every collection is an array
literal: the product of the counts for several collections, and the minimum for
`zip(a, b)`. A single array literal also reports which elements were added and removed.
Anything else reads "case delta: not static". When the `arguments:` text is unchanged there is no
case delta at all (`nil`), static or not.

**D9. Non-test code in test files is test support (amended by E106: an assertion helper of a suite that only its own tests call, folded at both revisions, is part of their bodies instead).** For each test target, the profile
reports *support items*: every declaration in a test-target file that is not a test
function, an import, or a bare type shell. That covers helpers, stored properties,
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
used in (a class's ancestors included), in each type around it, then at file scope, a `private` declaration only in
its own file. What a superclass calls is looked up from the test's own class too, which may override it. A type's
name reaches what the type declares, without the test suites nested in it and without what extensions declare
`private` (a `private extension`'s members too): those are reached where a declaration in their file uses their name
as a member, for a test suite's own extension beside the suite's name (`Ledger.sample()`, `ledger.isBalanced`) or,
in a suite, as a bare name no type around it declares (`check()` from a `private extension XCTestCase`; a global of
that name counts too). A type counts as a test suite when it holds tests at either revision. The suite's setUp,
`init` and attributes always count, a stored property only when something reached names it. So a test that moves out
of a suite with traits (`.tags` too) or a conformance the other lacks is marked, as is one whose helper has another
access level there: texts are compared, as they are for items. Not seen: any other member of a value, an outer
overload behind an inner declaration of the name, a resource of the same name in another target, and helpers in
test-support targets (SW-10).

**D10. Changed non-Swift files under `Tests/<Target>/`** are `resource/snapshot` and
mark that target Support-affected (cause `resource`).

**D11. Any `Package.swift` change marks every test Support-affected** (cause
`manifest`). This is the over-approximation CL-2 asks for while the declaration diff
(SW-9) is not built: `dump-package` runs the manifest. A `Package.resolved`-only change
is classed `manifest` but marks nothing; dependency versions are EX-10 disclosure, not a
class cause.

**D12. Direction rules** (`assertions_equivalent`, SW-16):
- Assertions are compared as multisets of signatures `(strength, relation, expected
  literals, tolerance, conditional, swallowed)`. For a comparison with an expected literal, the
  *subject* operand text is not part of the signature: renaming a local is structural (CL-3
  acceptance). For a relation with no expected literal (`truth`, `false`, `nil`, `not-nil`,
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
  initializer became; an unpaired binding is inlined as its inline form (recursively, depth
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
  a local's initializer are structural, while asserting on a different variable, a different
  tuple element, a reassigned value, a fabricated error, or a local stub of the called function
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
  the re-pointed locals of its subject stand for. It is decided from all the bindings at once, so declaration
  order does not matter. When the old values moved on too (back round to the name, or to a name the base lacks),
  that is enough. When they are gone, nothing is re-pointed if the two definitions differ only in literals
  (`make(1)`, `make(2)` → `make(2)`, `make(3)` is an input change), if the new value is a single literal, or if
  one value is computed from the other (`let raw = load()`, `let value = unwrap(raw)` → `let value = load()`
  drops a step). Two single literals, pattern bindings, nested functions and closure parameters are never
  re-pointed. Bindings of one name pair by equal definition before declaration order, so reordering blocks that
  share a name is structural.
- Known limit: these read structural. A binding that keeps its name while its initializer becomes one
  no base local had (`validate(s)` → `lint(s)`), since a renamed helper looks no different; a local
  computed from re-pointed ones (`merge(a, b)`), as `merge(b, a)` does; and a name re-pointed from
  one single literal to another when the literals keep their order (`a = 1, b = 2` → `b = 1, c = 2`).
- Expected literals are canonical: trailing commas dropped in array and dictionary literals,
  integer and float literals compared by value (`1_000` = `1000`, `0xFF` = `255`,
  `5` = `5.0`), string
  literals by content (raw `#"…"#` delimiters ignored), `"a" + "b"` of string literals is one
  literal, and `Type.member` with a capitalised base counts as a literal like `.member`.
- Orientation is canonical: a literal on the left of an ordering relation is mirrored
  (`5 < x` is `x > 5`), so swapping operands shows as a relation change.
- Unpaired removed assertions → `looser`; unpaired added → `stricter`. Removed and added
  together are paired in source order and compared pair by pair.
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
  becomes swallowed is `looser`; the reverse is `stricter`.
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
  `looser`; only stricter → `stricter`; any `changed`, or looser together with stricter → `changed`.
- Unrecognised assertion-like calls (a name starting with `assert`, `expect`, `verify`, or
  `check` that is not a known form) are opaque: any change to their text is `unknown`. A body
  with syntax errors on either side is `unknown`. `unknown` means assertive (CL-3).
- A `catch` that records the failure (`Issue.record`, `XCTFail`, an assertion, or a
  `throw`) is not swallowing. `try #require(try? f())` is the safe form from SW-1, so
  `try?` inside an assertion's own arguments is not counted.

**D13. Input literals** are the literal tokens of the body in source order, except
expected-value operands and message arguments of assertions. Implicit-member (`.small`) and
capitalised `Type.member` expressions count as input literals too, and literals are
canonicalised as in D12. The callee of a call (`.make(…)`, `.forTesting(in:)`) is not an input
literal; its literal arguments are. If assertions are
equivalent and the input literal list differs, the row is Modified-input. In M1, a
property test's `count:` is an input literal, so a trial-count change is Modified-input
and never structural. That matches the PRD's recommendation until SW-16b exists.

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

**D17. `revid classify` and a dirty tree.** Classification reads committed trees only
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
or the conventional `Sources/<name>` / `Tests/<name>` (also `Source`, `src`, `srcs`); files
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

**D21. XCTest classes across files.** A module-wide pass collects class declarations,
superclasses and extensions in each test target. A class is an XCTest class when its superclass
chain inside the target reaches `XCTestCase`, or when its superclass is not declared in the
target and the class declares at least one `test*` method (an assumption, reported as a
snapshot note with a count). Classification checks that assumption in the package's other targets where a row depends
on it (#48, `OutsideSuperclassScan`): when the class was an XCTest class at the other revision for another reason or
through another superclass; when it is new and an XCTest class is gone; and when a changed file of a target its file
imports, another test target included, contains the superclass's name or `XCTestCase`. The superclass is looked up in
the package's targets that the file naming it imports (`PackageTypeLookup`), and so is each class above it. Only a
declaration that the file can see counts (`TypeAccess`): a `package`, `public` or `open` one, or an `internal` one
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
Elsewhere, and in `revid inventory`, which reads the test targets only, the assumption is not checked. `NSObject` and
the common standard library protocols are known not to be `XCTestCase`; a class or typealias that `#if` clauses declare several times is judged by a
declaration that may make it a test class, if there is one. `test*` methods in extensions of an XCTest
class are tests.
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
  inventoried: … (D25)`, when there is such a file.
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
