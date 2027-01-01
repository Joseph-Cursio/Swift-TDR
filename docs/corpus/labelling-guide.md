# Labelling guide

Guide version **v0.1 (pilot)**. After the pilot the version becomes v1.0, and it stays fixed for the main round.

This guide is for the labellers and the adjudicator. Read it whole once, and keep it open while you work. It is all
you need: you get it as a single file, together with your forms and diffs.

You will judge merged pull requests (PRs) from public Swift packages on GitHub. There are two judgements:

| Judgement | What you mark | Phase |
|---|---|---|
| **Commit marks** (part B) | each commit of a PR's own history: `structure`, `behaviour`, `tangled` or `unclear` | 1 |
| **PR type** (part A) | each PR, once: one type from a closed list | 2 |

The rules and the procedure come first. The definitions are in parts A and B, and you will come back to them often.

## The rules

Your labels are the reference against which a code-review tool, TD-Review, is measured. If anything from that tool, or
from each other, influenced your labels, the measurement would be circular. So:

1. **Open only what this guide lists:** this guide, your forms, your diffs, and in phase 2 the PRs' GitHub pages.
   You may search the web or read Swift's documentation to understand an API. **Don't open the TD-Review repository or
   any file in it**, even though it is public: it holds the tool's output about these very PRs.
2. **Label alone.** Don't discuss a PR or a commit with the other labeller, or with anyone else, until the
   coordinator says that both of you have handed in both phases.
3. **No assistant labels for you.** Neither an AI assistant nor any other tool may classify, summarise or explain a
   diff for you. You must not be one of TD-Review's authors, nor have seen TD-Review's output about these PRs.
4. **Phase 1 sees no commit message.** A commit is marked from its diff alone. Until you have handed in your phase-1
   form, don't open any GitHub page of a repository you recognise in a diff: no PR page, commit list, blame, branch
   or code search. The diffs often show which repository they come from (paths, README badges, file headers). That
   is expected, and the rule is to not look further.
5. **Say what you saw.** If you see a commit message, a PR page or anything from TD-Review before you should, write
   `message seen` or `td-review seen` in that row's `notes` and carry on. A mark with that note can be set aside; a mark
   that hides it cannot.
6. **Run nothing.** Don't clone or build the repositories. Their code is untrusted, and nothing here needs it run.

## The procedure

1. **Phase 1, commit marks.** You get `marks/`: the form `va8-<you>.tsv` and the folder `commits/`. In `commits/`,
   each packet is one PR's history, one diff per commit, named `1-of-4.diff`, `2-of-4.diff` and so on; `1` is the
   PR's oldest commit. Packet names start with `p` and say nothing about the PR. Mark every row of the form (part
   B). Read a packet's diffs in order: each shows one commit against the commit before it, and you may look at the
   packet's other diffs for context. Write the packet's total minutes on its first row. Hand the form back and
   don't change it afterwards.
2. **Phase 2, PR types.** Once your phase-1 form is back, you get `types/va7-<you>.tsv`: one row per PR, with its
   GitHub link. Open the link, read the description and any linked issues, and look at "Files changed". Fill in
   `pr_type` (part A) and `minutes` for every row, and hand the form back.
3. **Adjudication.** A third person, the adjudicator, decides every item where the two labellers differ or either
   wrote `unclear`. The adjudicator is bound by the same rules, and works in the same order: first
   `marks/adjudicate-marks.tsv`, from the diffs in `marks/commits/` and the labellers' marks and notes only, with no
   GitHub page open; that form goes back before `types/adjudicate-types.tsv` comes, to be decided with the PR pages. A decision may be
   a label neither labeller chose. Fill in `decision`, and `decision_notes` when it helps.
4. **The pilot.** Before the main round, a pilot of 10 PRs tests this guide. Once all its forms are in, the labellers
   and the adjudicator discuss the disagreements together and decide what the guide should say; the coordinator only
   writes it down, and the change log names who decided. Pilot labels are never used as data. Whoever took part in
   the pilot should not label or adjudicate the pilot's PRs again in the main round; the coordinator gives those PRs
   to others where possible, and otherwise records that they were seen before.

### Time

Record honest minutes, reading included, rounded up to whole minutes. They are the first measurement of how much
labelling a person can do, and that sets how large the later samples can be.

## Part A: the PR type (phase 2)

One type per PR, from this list:

| Type | The PR's purpose |
|---|---|
| `bug-fix` | make the code do what it was already meant to do |
| `feature` | add a capability: a new API, option, input the code accepts, or platform it runs on |
| `behaviour-change` | change existing behaviour on purpose, not as a fix: a new default, another output format, an API renamed, removed or deprecated, other error semantics |
| `refactor` | change the production code's shape and keep what it does, performance work included |
| `tests` | add or change tests or test helpers, and nothing else |
| `maintenance` | keep the package building and shipping: build files, packaging, CI, tooling, dependency versions, toolchain or language-mode updates, warning fixes, release metadata; production edits made only so it keeps building |
| `docs` | documentation, comments, doc comments, README, examples and demo apps, licence |
| `unclear` | you cannot tell after a reasonable look. Say why in `notes` |

**Production code** is the code of the package's library and executable targets: what users of the package run.
Tests, examples, demo apps, docs and build files are not production code.

### Deciding

1. **Does the PR change what the production code does,** for any caller, user or program that depends on it?
   - **Yes:** the type is `bug-fix`, `feature` or `behaviour-change`, even when that change is not what the PR is
     mostly about. Choose by the main purpose of the parts that change behaviour: a feature that fixes a small bug
     on the way is a `feature`. When two purposes weigh the same, the first in this order wins: `bug-fix`,
     `behaviour-change`, `feature`. Write the PR's other purposes in `notes`.
   - **No:** go to 2.
2. **Did the production code change, other than in comments and doc comments, and other than only to keep it
   building?** Yes: `refactor`. No: go to 3.
3. Take the first that fits, in this order: `tests` if the tests changed; `maintenance` if build, packaging, CI or
   dependencies changed, or production code changed only to keep it building; `docs` otherwise.

Judge by the code. The title and description tell you the intent, but they can be wrong: a change called a
"refactor" often changes behaviour. When the code and the description disagree, the code decides. Write the
disagreement in `notes`.

### Edge cases

| Case | Type | Why |
|---|---|---|
| A fix for a compiler error on a newer Swift, or for a platform that did not build | `maintenance` | No behaviour changes for code that already ran |
| A Swift 6 or language-mode migration: `Sendable`, `@MainActor`, `nonisolated`, `@preconcurrency` annotations | `maintenance` | Unless the PR's stated purpose is a new capability for callers (`feature`), or runtime behaviour visibly changes, for example work moved onto another actor or a lock replaced (`behaviour-change`) |
| Dependency version bump, `Package.resolved` only | `maintenance` | Even though behaviour may change through the dependency |
| A new dependency used to implement something new | the something new | The dependency serves the purpose |
| Making a type `public` or `Sendable` so that callers can use it, outside a migration | `feature` | A capability callers did not have |
| Deprecating an API (with a replacement) | `behaviour-change` | Callers see a new warning and a new path |
| A public name renamed with no deprecated alias | `behaviour-change` | Callers break |
| Fixing a typo in a user-visible string or error message | `bug-fix` | The output was wrong |
| Fixing a typo in a comment or doc comment | `docs` | |
| Logging added or changed | `behaviour-change` | Unless it fixes logging that was wrong: `bug-fix` |
| A test added for behaviour that already worked | `tests` | No production change |
| A fix whose new test is the only evidence that something was wrong | `bug-fix` | The production change makes the new test pass |
| Performance work that keeps results | `refactor` | Write `performance` in `notes` |
| Code moved between files or modules, all public names kept | `refactor` | |
| Example app, demo target or DocC tutorial only | `docs` | Not what users of the package run |
| A generated file regenerated (protobuf, OpenAPI) with no hand change | the purpose of the generator change, else `maintenance` | |
| A revert of earlier work | step 1 applied to what the revert restores | |
| A large PR that does many things | step 1: any behaviour change decides | List the other purposes in `notes` |

## Part B: the commit marks (phase 1)

Each own commit of the PR is marked from its diff alone, against the commit before it. A merge commit inside the PR
is shown against its first parent and marked like any commit. Commits that only bring the base branch up to date are
not shown, so a diff's context lines can hold code that no earlier diff added.

**Part B is not part A in miniature.** Commit marks follow the commit-review view of a history: a step either
changes what the code does or what the tests say it should do (`behaviour`), or it only changes shape
(`structure`). So tests and build inputs count here in a way they don't in part A, and four cases differ on purpose:

| Change | Part A, as a whole PR | Part B, as a commit |
|---|---|---|
| Tests only, saying something new | `tests` | `behaviour` (a spec step) |
| A dependency version or `Package.resolved` | `maintenance` | `behaviour` (different code runs) |
| A language-mode change | `maintenance` | `behaviour` (the compiled meaning can change) |
| CI configuration | `maintenance` | `structure` (nothing runs differently) |

| Mark | The commit |
|---|---|
| `structure` | changes the code's shape, not what it does: a tidying or refactoring |
| `behaviour` | changes what the code does, or what the tests say it should do: a spec, fix, feature or behaviour change |
| `tangled` | does both: a behaviour change *and* a structure change that the behaviour change does not need |
| `unclear` | you cannot tell from the diff. Say why in `notes`. It counts like `tangled` |

### Behaviour

A commit is `behaviour` when someone could observe a difference: a caller of the package's public API, a user of its
program, or a test.

- **Results:** different results, errors, side effects, output text, logging, timing values (a timeout, a delay), or
  concurrency semantics (what runs on which actor, queue or thread, what a lock protects).
- **Public API:** what is visible outside the package changes. A `public` or `open` declaration added, removed,
  renamed or re-signatured, including `throws`, `async`, `Sendable`, default argument values and availability.
- **Tests that say something new:** a new test; an assertion added, removed or changed; an expected value,
  tolerance or test input changed. This is a spec step, and it is behaviour even when no production line changed.
- **Manifest changes to what runs:** a dependency added, removed or re-versioned, a `Package.resolved` change, a
  target, product, platform or resource added or removed, a language mode, a define, an optimisation setting.
- **Resources** that the library or executable loads at runtime.

### Structure

A commit is `structure` when nobody could observe a difference.

- **Reshaping:** renaming anything not visible outside the package; extracting or inlining a function, type or
  variable; moving code between files; reordering declarations; splitting or merging files; an equivalent
  formulation.
- **Access levels:** moving between `private`, `fileprivate`, `internal` and `package` is structure, whoever calls
  the code. A new caller is judged by what that caller does.
- **Text:** formatting, whitespace, comments, doc comments, `// MARK:` lines, `import` order.
- **Test refactors that keep what is asserted:** renaming a test, extracting a helper, sharing setup, moving a test
  to another framework with the same assertions. Check that no expected value changed before you mark one.
- **Code that only compiles now:** an edit made only so the code compiles, or to remove a warning, with the same
  logic: an `await` or `try` added to the same call, a type annotation, an explicit `self`. A change that alters
  initialisation or concurrency to get there is behaviour (see Results).
- **Diagnostics-only settings:** warning flags, a stricter concurrency-checking level that only adds diagnostics, a
  `swift-tools-version` raised with the language mode unchanged. Write `non-code` in `notes`.
- **Outside the shipped code:** README, CI configuration, `.gitignore`, editor settings, licence, example and demo
  apps (their code, assets and Xcode projects), DocC catalogs (their articles, images and tutorial code). Write
  `non-code` in `notes` when a commit holds nothing else.
- **Performance work that keeps results.** Write `performance` in `notes`.

### Tangled

`tangled` is for a commit that could have been two, one that changes no behaviour and one that does, and that a
careful author would reasonably have split.

- **Tangled:** a bug fix plus an unrelated rename across files; a new feature plus a whole file reformatted; a test
  assertion changed plus an unrelated extraction of production code. The structure part is a separate idea that a
  reviewer would comment on separately.
- **Not tangled:** reshaping that the behaviour change needs (adding a parameter and threading it through callers,
  extracting a function so the fix can call it twice); incidental tidying in files the commit touches anyway (a
  formatter's rewrap of a few lines, a fixed comment typo, an `import` reordered, a signature re-spelled); a
  behaviour change plus its own tests, which is one behaviour step.

When in doubt between `behaviour` and `tangled`, ask whether you would ask the author to split the commit in a
review. If yes, it's `tangled`.

### Edge cases

| Case | Mark |
|---|---|
| A commit that only adds tests | `behaviour` (a spec step) |
| A commit that only renames tests or extracts test helpers | `structure` |
| A commit that only changes `Package.resolved` or a dependency version | `behaviour` |
| A commit that only edits CI configuration | `structure`, `non-code` in `notes` |
| A commit that fixes the build an earlier commit of the PR broke | judged against the last commit that built; `build fix` in `notes` |
| A merge inside the PR | by its diff against its first parent, like any commit |
| A revert of an earlier commit | by its own diff: undoing a behaviour change is `behaviour`, undoing a tidying `structure` |
| A file deleted and a file of the same name added elsewhere | probably a move with edits: compare the two before marking. Git shows a move as a rename only when enough of the file stays the same |
| A diff too large to read (generated files, a vendored library) | judge by the parts that are not generated; if you can't, `unclear` with `too large` |
| A binary file only | `behaviour` if the library or executable loads it at runtime, else `structure` |
| Deprecation attributes only | `behaviour` |
| A file whose content names people, dates, PRs or commit messages (a header comment, a changelog, a co-author line) | it is file content: mark the commit by what it changes. What it says about other commits is no evidence about them |

## The forms

The forms are tab-separated text; a spreadsheet (Numbers, Excel, LibreOffice) opens and saves them. Keep the header
row and the column order, and add no columns or rows. Copy each label exactly as this guide spells it, in lower
case and with British spelling (`behaviour`). Save as tab-separated text in UTF-8 (Excel's "UTF-16 Unicode Text"
works too).

`va8-<you>.tsv` (phase 1):

| Column | Filled by | Content |
|---|---|---|
| `packet` | coordinator | the packet's folder under `commits/` |
| `commit` | coordinator | `1-of-4` and so on: the diff's file name without `.diff` |
| `guide_version` | coordinator | this guide's version |
| `mark` | you | `structure`, `behaviour`, `tangled` or `unclear` |
| `minutes` | you | on each packet's first row: whole minutes for the packet; empty on its other rows |
| `notes` | you | free text, optional (required for `unclear`) |

`va7-<you>.tsv` (phase 2):

| Column | Filled by | Content |
|---|---|---|
| `pr` | coordinator | `owner/name#N` |
| `url` | coordinator | the PR's GitHub page |
| `guide_version` | coordinator | this guide's version |
| `pr_type` | you | one type from part A |
| `minutes` | you | whole minutes for this PR |
| `notes` | you | free text, optional (required for `unclear`) |

## The pilot's questions

The pilot is 10 PRs and about 20 commits; some PRs come with a packet, some only with a phase-2 row. It answers:

1. Can a labeller follow the guide without asking anyone? Write each question you had in `notes`.
2. Where do the labellers disagree, and does a sentence in this guide explain it?
3. How many minutes does a PR take, and a commit?
4. Do the forms and the diffs work in your tools?

## Worked examples

These PRs are from public Swift packages, and none of them will be among those you label. Open their pages: the
reasons below are short.

### PR types

| PR | Type | The deciding reason |
|---|---|---|
| apple/swift-argument-parser#961 | `bug-fix` | `--opt=` swallowed the next argument. The fix makes the parser do what it was meant to do, and adds tests |
| apple/swift-log#522 | `bug-fix` | A metadata provider passed to the handler was never called. Issue #521 reports it |
| pointfreeco/swift-case-paths#248 | `bug-fix` | An earlier PR stopped other macros from expanding case paths by accident. The fix restores it |
| pointfreeco/swift-custom-dump#170 | `bug-fix` | The dump numbered some objects inconsistently with its own convention. The output changes, but to what the library already did elsewhere. Had it chosen a new convention, it would be `behaviour-change` |
| apple/swift-algorithms#246 | `maintenance` | It adds an Xcode project. The one production edit, behind a new build flag, only lets that project build |
| apple/swift-system#367 | `bug-fix` | It is mostly Swift 6 preparation (`maintenance`), but one commit makes `umask()`'s store atomic on Windows, a race fixed. By step 1, a behaviour change decides; `notes`: "mostly Swift 6 preparation" |

### Commit marks

You see commits without their messages; the messages are quoted here only to name the commits.

| PR | Commit (by its message) | Mark | Why |
|---|---|---|---|
| apple/swift-argument-parser#961 | "Fix --opt= silently consuming next positional token" | `behaviour` | The fix and its tests: one step |
| | "style: fix swift-format lint errors in option tests" | `structure` | Formatting in tests |
| | "Migrate empty-value option end-to-end tests to Swift Testing" | `structure` | The same assertions in another framework, if no expected value changed. Check that before marking |
| apple/swift-log#522 | "Fix metadata provider handling …" | `behaviour` | The fix and its regression tests |
| | "updated docs" | `structure` | Doc comments only |
| apple/swift-async-algorithms#451 | "Preserve debounce upstream failure without demand" | `behaviour` | The fix and one test |
| | "Add debounce upstream failure regression tests" | `behaviour` | New tests only: a spec step |

## Change log

- v0.1: first version, for the pilot. Written by the coordinator, a TD-Review author.
