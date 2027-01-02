# TD-Review

TD-Review helps you review a pull request of a Swift package. It runs the tests from before and after the pull request
against the code from before and after it, and shows what that says about the change: which results moved, which new
tests really check the new code, and which edited or deleted tests hide that something broke. It prepares a review
and doesn't approve anything.

The name stands for Test-Driven Review. The tool was called `revid` until 2027-01-01
(E150 in [docs/execution-decisions.md](docs/execution-decisions.md)): rename a `.revid.yml` to `.td-review.yml`.

## Getting started

You need a Mac with macOS 15 or later, git, and Swift 6.4 (`swift --version` shows yours). Swift 6.3 and versions after
6.4 are accepted, but not tested. TD-Review works on Swift packages, not on Xcode projects: if `swift test` works in your
package, TD-Review should too.

### Install

There is no ready-made download yet, so build it from the source. That takes a few minutes:

```bash
git clone https://github.com/Joseph-Cursio/Swift-TDR.git
cd Swift-TDR
swift build -c release --product td-review
mkdir -p ~/bin
cp .build/release/td-review ~/bin/
```

Any folder on your `PATH` will do in place of `~/bin`. Check it with `td-review --version`. If the shell doesn't find it, add
the folder with `export PATH="$HOME/bin:$PATH"`, and put that line in `~/.zshrc` to keep it.

### Check a pull request

**`td-review pr` builds and runs the pull request's code on your Mac, without a sandbox.** Use it only for code that you
would run yourself. For a stranger's or an AI agent's, see [Code you don't trust](#code-you-dont-trust).

In your own clone of the package, check the pull request out first. With GitHub's command line tool:

```bash
cd path/to/your/package
git fetch origin
gh pr checkout 12
td-review pr
```

`git switch main` takes you back to where you were.

Without it:

```bash
git fetch origin
git fetch origin pull/12/head:pr-12
td-review pr --head pr-12
```

TD-Review prints a warning, then a line whenever a step begins, such as `41 s  new code: building`, and the report at the
end. `--quiet` leaves those lines out. They are on standard error, so a file with the report doesn't get them. A very
small package takes about a minute. For others, expect about three times as long as a clean build and test of the
package, and sometimes five. TD-Review works on copies and doesn't touch your checkout itself.

- **Your own branch:** commit your work, then run `td-review pr` on the branch.
- **A pull request into another branch** than the default one, such as a release branch: name the commit that it started
  from, or other people's commits on that branch are judged too:
  `td-review pr --base "$(git merge-base origin/<that branch> HEAD)"`. With `--head pr-12`, write `pr-12` in place of `HEAD`.
- **A merged pull request,** whose page names the commit that merged it: `td-review pr --base <commit>~1 --head <commit>`.
  The commands above would find nothing to compare then, and stop with "base and head are the same commit".
- **Tests that need a variable of your shell:** `td-review pr --pass-env NAME`.

### Code you don't trust

A pull request's code can do on your Mac whatever you can: read your files, use your keys, send them away. To judge one from
someone you don't know, run it in a virtual machine that has no network and is deleted afterwards. A script in this
repository does that with [Tart](https://tart.run), on a Mac with Apple silicon.

Once, prepare the machine. This downloads an image with macOS and Xcode, about 70 GB, and takes about 100 GB on your disk:

```bash
brew install --cask tart
Scripts/review-in-vm.sh --prepare
```

Then, in your own clone of the package, fetch the pull request but don't check it out, and give the script its name:

```bash
git fetch origin
git fetch origin pull/12/head:pr-12
~/path/to/Swift-TDR/Scripts/review-in-vm.sh pr-12
```

It prints the same report as `td-review pr`, and takes its options, such as `--base` and `--format markdown`, except for
`--head`, `--package-path`, `--config`, `--pass-env` and `--keep-workspaces`. For a package in a subfolder, run it in that
folder. For a very small package it took 85 seconds, where `td-review pr` on the Mac itself took 47.

- **Packages with dependencies don't work yet.** The machine has no network to fetch them with, so the script stops and says
  so. Git submodules stay empty.
- **There is a limit of 60 minutes,** because harmful code may try to run forever. `LIMIT_MINUTES=120` before the command
  gives a large package more. Control-C stops it at any time, and deletes the machine.
- **It protects your Mac, not the report.** In the machine, the tests and TD-Review run as the same user, so code that means
  harm could change what the report says. Still read the diff.
- **A new Xcode needs a new machine:** `tart delete td-review-golden`, then prepare it again with `IMAGE=` and the image of
  [that version](https://github.com/cirruslabs/macos-image-templates).
- **To get the disk space back:** run `tart delete` with each name in `tart list` that starts with `td-review-` or with
  `ghcr.io/cirruslabs/macos-golden-gate-xcode`. Any others aren't TD-Review's.

### Read the report

Read it beside the diff: it says what changed in behaviour, and where to look, but doesn't show the changed code. Start at
the top, with the warnings if there are any. Then a line says how many tests give another result with the new code. The
next few lines sum up the table below them, and "unknown" or "not run" there is normal. The table shows each test that
matters in up to four runs:

| | Old tests | New tests |
|---|---|---|
| **Old code** | R00: how things were | R01: do the new tests notice that the change is missing? |
| **New code** | R10: does the change break what was tested before? | R11: how things are now |

`FAIL@A` means that a check in the test failed. So a new test that reads `FAIL@A` under R01 and `PASS` under R11 fails
without the change and passes with it: it really tests the change. A dash means that the test doesn't exist in that run.
Tests that nobody edited and that pass before and after are only counted, as "held", and `--all` lists them.

Under the table, each finding that needs a look says why it was made, and why it may be harmless. "How to read it" explains
the labels. "Provenance", below that, records how the run was made, and you can skip it.

[Specs](Specs/README.md) shows what TD-Review concludes in which case, by example. [docs/rules.md](docs/rules.md) has every
finding.

## Design

The spec is [docs/TDR PRD v1.0.md](docs/TDR%20PRD%20v1.0.md). The rest of this page is for people who want the
details, or to work on TD-Review. `§`, and IDs such as `EX-1`, refer to the spec, and `E1` or `D1` to the decisions in
[docs/execution-decisions.md](docs/execution-decisions.md) and
[docs/classification-decisions.md](docs/classification-decisions.md).

### Layout

| Target | Role | PRD |
|---|---|---|
| `TDReviewCore` | Language-neutral model: outcomes, change classes, arms and tiers, verdict levels, test identity, per-run cell results and capability flags, the FI-9 deny-list | §6, §7, §9, §11.2 |
| `TDReviewSwiftProfile` | The Swift profile: runner-ID parsing, the package layout read from `Package.swift`, the SwiftSyntax test inventory, and the readers that turn a `swift test` run into outcomes | §11, §12 |
| `td-review` | The CLI | §9 |
| `TDReviewCorpus` | M0's random-sample corpus: the frame, seeded draws and the ledger, fetching, the static screens, buildability by cause and run sheets (E107; the Swift screen is `TDReviewSwiftProfile`'s `SwiftStaticScreen`) | §13.3, §16 M0 |
| `corpus` | Its CLI: `frame`, `draw`, `fetch`, `screen`, `build`, `sheet`, `ledger` (`docs/corpus/README.md`) | §13.3 |
| [`Specs`](Specs/README.md) | What TD-Review does, as Gherkin scenarios that `swift test` runs: the rule table, `.td-review.yml`, the change classes | §6, §7.7, §9 |
| `Probes/StreamProbe` | The M0 probe package (not built by the root package) and what Swift 6.4 reported for it | §16 M0 |
| `Probes/OwnTestingProbe` | What `swift test` writes for a package with a swift-testing release of its own, whose tests read INFRA (E124) | §12.1 |

### Build and test

```bash
swift build
swift test
swiftlint lint
swift run doc-lint
```

`doc-lint` (the PRD's M0 doc-lint) checks that every requirement ID, decision and § or Appendix
reference in the PRD, the docs, the guides, the specs and the Swift sources names something defined; what it
reads, its change-log allowlist and its check of quoted golden strings are E82, E83 and E122 in
[docs/execution-decisions.md](docs/execution-decisions.md).

[Specs](Specs/README.md) is the place to start reading about what TD-Review concludes from a test's results: each
scenario in `Specs/Features` gives an example and its answer, and runs as a test
(`swift test --filter '^TDReviewSpecs\.'`).

## Running the matrix

Type these in your package's folder, or add `--package-path <folder>`:

| Command | What it does |
|---|---|
| `td-review pr` | The report. The base is the merge-base of `HEAD` and the default branch |
| `td-review pr --base <rev> --head <rev> --all` | The same for two commits. `--all` also lists held rows |
| `td-review pr --tier 0` | Runs only R00 and R11, which is what CI already shows |
| `td-review pr --format markdown` | The pull request comment, in GitHub-flavoured Markdown |
| `td-review config --explain` | The settings that `td-review pr` would use, and where each came from |
| `td-review rules` | The §7.7 rule table ([docs/rules.md](docs/rules.md)) |
| `td-review schema` | The JSON Schema of `td-review pr --format json` |
| `td-review clean` | Stops and removes what killed runs left. `--dry-run` only says what that would be |

To try a change to TD-Review itself, type `swift run td-review` in this repository, with `--package-path` for the package to
judge: without it TD-Review judges its own code.

**`td-review pr` runs the code of both commits on your machine without a sandbox** (manifests, plugins, macros and
tests), so that code can read and change your files and use your network access. Run it only on code you would
run yourself (NFR-9), or [in a virtual machine](#code-you-dont-trust). Builds and dependency resolution get only the
toolchain, path, network and language variables of your
environment, and tests fewer, so an access token in your shell is not handed to them (NFR-13). That helps against accidents,
not against code that looks for the token: it can read it from TD-Review's own process, or from your files, and a build can
sign in with the keys of your SSH agent (E116). A package whose build needs
another variable gets it with `--pass-env NAME`, as do its tests; in the report its value reads `<NAME>`.

`td-review pr` runs four arms: R00 (old code, old tests), R01 (old code, new tests), R10 (new code,
old tests) and R11 (new code, new tests). It writes each commit's tree to a scratch workspace
(the checkout is never touched), builds it, and runs its Swift Testing and XCTest tests under
pinned controls (deterministic hashing, UTC, POSIX locale, a fresh home per process; on macOS
Foundation's temporary directory and UserDefaults are still shared) and a 120 s inactivity
watchdog, which does not count the time the machine sleeps. The hybrid arms swap the other revision's test tree into the same workspace and
rebuild incrementally; a test that does not compile against the other code is left out and reads
DNC(unit), a file with such an error outside its tests is emptied and its other tests read DNC(collateral), and targets whose manifest declarations differ
read HARNESS-INCOMPATIBLE. A hybrid runs only the rows meaningful in it, and its pure partner
reruns the same selection so the two are compared like with like. Tests a crash or hang left
without an outcome are rerun one per process (CRASH, TIMEOUT or UNATTRIBUTED), cells that flip
are repeated alone in fresh processes, and everything TD-Review started is killed when it finishes
or is interrupted. If TD-Review itself is killed (`kill -9`, a crash), its tests go on: `td-review clean` then stops
them and removes the run's files. It stops only commands that TD-Review noted down when it started them, and names
any other process that works in the run's folder. Runs made with `--keep-workspaces` stay until
`td-review clean --kept` (E135). It doesn't look at what a `revid` build left, which is in `revid-arms` in the
temporary directory.

One thing stays after every run: small folders called `TemporaryDirectory.` and six characters, in the temporary directory
(25 for a package with two tests). Each holds one empty file. The Swift compiler's driver makes them in every
`swift build` and `swift test`, also without TD-Review, and
[doesn't remove them](https://github.com/swiftlang/swift-driver/issues/1720). TD-Review leaves them alone, as it can't tell its
own from those of a build of yours that is still running (E157).

Every row is then judged by the PRD's §7.7 rule table ([docs/rules.md](docs/rules.md)): each
finding has a rule ID (U2 Regression, N1 Demonstrates change, X1 Deleted instead of fixed, …), a
level from `most-suspicious` to `neutral`, why it was flagged and why it might be benign. A cell
that is not determinate (FLAKY, a DNC no rule names, an arm outside the tier) makes the row
Indeterminate with the cell named. A known issue that happens (`withKnownIssue`, XFAIL) reads as a
pass, unless the test also passes without it on one side, or it wasn't seen on the old code and may be
the pull request's own bug (E127). Production hunks are linked to the tests whose bodies
reference their changed symbols (`[static]`), which decides a dropped test's X1 versus X1r.
The report prints "k of n tests change outcome between old and new code (by level)", the level
counts, the tests that fail on the new code, whatever made them fail (E126), the tests whose finding
the known-flaky list turned into a note and would be suspicious or above (E128), the tests the pull
request deletes or silences (E129), the shared test code
and test data that changed, with how many tests may use each file (E125: a fact, since a weaker
helper can leave every test passing), a test-quality block over new and modified tests (counts
only, never a score) and a `lead:` line. Then come the table, with its finding and where-to-look columns (neutral rows
collapsed, groups by cause, at most 50 entries), and the hunk view (`WHERE TO LOOK`: each
production hunk with the tests linked to it, their levels and their old → new cells). The table
comes first only when a new or modified test discriminates or a test changes outcome; otherwise
the hunk view does, and the `lead:` line says why. Below the table stands what was
edited in each edited test it shows, such as `expected 150 → 0`, with the test's file and line (E143), then why each
kind of finding was made and why it may be harmless. The evidence follows: each failure's message and place, with the author's text and the values the framework gave below it (E152). Then come a legend with only the labels this report uses,
and a shortened provenance block: the commits, the tools, the limits every reader needs, and what was
unusual about the run. `--provenance` prints all of it, and the full timing (E136).
`--format json` writes a versioned document (`schema_version` 1.14) whose JSON Schema is
[docs/schema/td-review-pr.schema.json](docs/schema/td-review-pr.schema.json) (`td-review schema` prints it);
Appendix A's document is [docs/conformance/ledger-pr42-m1.json](docs/conformance/ledger-pr42-m1.json).
Every format ends with a timing block (the terminal's has only the total without `--provenance`): per arm, the wall seconds of writing the workspace,
dependency resolution, swapping test trees, the build (with its compile-repair rounds), each
channel's test run, the selection runs, rebuilds after a swap, isolated reruns and repeats; then the
total, the head build+test (R11's resolution, build and own test run) and the cost multiplier
(total ÷ head build+test), and, when the machine slept during the run, how long it slept (the
phases running then still count it). Everything above it is byte-identical across runs of the same commits;
the block is not, so compare runs without it: `jq 'del(.timing)'` on the JSON (its top-level
`timing` object), the text up to the blank line before `Timing (wall clock, …` or `Time, which differs …`, the comment up to
its `Timing` details.
`--format markdown` writes the PR comment: the headline, at most five suspicious-or-above
entries with what was edited in their tests, why each was flagged and why it might be benign, the hunk view, one collapsed
section per lower level, and the provenance. Test names, messages and paths only ever appear as
code, so a test name cannot inject Markdown or HTML or mention anyone. Appendix A's comment and
terminal report are [ledger-pr42-m1.md](docs/conformance/ledger-pr42-m1.md) and
[ledger-pr42-m1.txt](docs/conformance/ledger-pr42-m1.txt).

A `.td-review.yml` at the package root sets the defaults. TD-Review reads the base commit's copy, so a PR
cannot change the settings it is judged by (`--config <file>` names another file):

```yaml
tier: 2                      # arms to run (EX-1)
repeat: 3                    # runs of each cell that flips (EX-5)
watchdog: 120                # seconds a test run may print nothing (SW-20)
test_support: [TestHelpers]  # targets that are test helpers whatever TD-Review infers (SW-10)
snapshots: ["**/__Snapshots__/**"]   # data the tests read; a change marks the tests support-affected
known_flaky:                 # a flip in these tests reads as a note; the headline still names a break (CF-2)
  - AppTests.ClockTests/expiresAfterTimeout()
pinned:                      # extra variables set in every test process (EX-11)
  FEATURE_FLAGS: "off"
```

Command-line options win over the file, and the file over TD-Review's defaults; the report's
provenance shows where each value came from (the terminal's only those that were changed, unless `--provenance` is given). Unknown keys are an error.
Exit codes: 0 report written, 2 usage, git or configuration error, or the same commit on both sides, 3 an arm could not run. When
no test could be compared for that reason, the report's first line says so and why, in the place of "k of n tests change outcome" (E153).
Decisions: [docs/execution-decisions.md](docs/execution-decisions.md) E13–E98 (E63–E81: the M1 P0 sweep; E82–E83: the doc-lint; E84–E89: the real-repository run; E90–E95: its open defects, E94 the timing block, E95 the watchdog's sleep-proof clock; E96–E98: the planted fixtures and the two defects they exposed).
The M0 real-repository run (20 PRs of ten packages, cost, the §12 [U] probe results, and the defects
fixed as E84–E95): [docs/m0-real-repo-run.md](docs/m0-real-repo-run.md).
The M0 [U] measurements in one place (coverage, mutation, shrink, crash-rerun and disk cost, the committed probes `Probes/CrashProbe`, `EnvProbe`, `ShrinkProbe` and `CostStudy`): [docs/m0-measurements.md](docs/m0-measurements.md). The PRD's use cases
(bug fix, refactor, behaviour change, suspicious PR) each run as a real PR in
`TD_REVIEW_E2E=1 swift test --filter UseCaseAcceptance`.
The planted fixtures (§13.3: each rule's planted defect and its control, and the property-test
fixtures) are in [docs/conformance/planted](docs/conformance/planted/README.md), with the complete
list in `catalogue.json` (E96): `swift test --filter Planted` checks their answer keys, and
`TD_REVIEW_E2E=1 TD_REVIEW_NETWORK=1 swift test --filter PlantedArmTests` runs them through `td-review pr`
(`TD_REVIEW_BIN=<path>` for a prebuilt binary; `TD_REVIEW_NETWORK=1` only for fixtures that resolve a pinned
package).

## Reading a test run

The readers that consume each run: A Swift Testing run
(`swift test --event-stream-output-path F --event-stream-version 6.4`) is read by
`SwiftTestingStreamReader`, and an XCTest run (`swift test --parallel --xunit-output F`, plus
its console) by `XCTestResultReader`. Each gives every test a §6.5 outcome with its evidence
(location, message, failure site) or, when its process died first, leaves it for an isolated
rerun. The mapping and the M0 findings behind it are in
[docs/execution-decisions.md](docs/execution-decisions.md) (E1–E12; Linux's XCTest console, E112). `run.sh` and `run-linux.sh` in `Probes/StreamProbe` and
`Probes/XCTestConsoleProbe` recapture the evidence on a new toolchain.

## Without running anything

```bash
td-review inventory
td-review inventory --format json
```

`inventory` lists the tests a SwiftPM package declares, with their location-free keys
(ID-2), body hashes (SW-13), traits, and collision flags (ID-3). It reads the files on disk, committed or
not, and finds the test targets in `Package.swift` without running it, as `classify` does (D19, D26). How it
found them goes to standard error. No arm is built or run.

```bash
td-review classify
td-review classify --base main~3 --head HEAD --all
td-review classify --format json
```

`classify` gives every test between two commits exactly one change class (§6.4): unchanged,
support-affected, modified-structural / -assertive / -input, new, dropped or silenced, and
lists every changed path with its class (IN-6). `--head` defaults to `HEAD`; `--base` defaults
to the merge-base of the head and the default branch, and the header says which was used
(IN-1), with a warning when the two are the same commit. With `--base main` the base is main's last
commit, so what others changed there since your branch started reads as if you had undone it; a
warning then says so and names a better base, as it does when a fork's main is out of date and
there is an `upstream` remote, or the branch follows the project's main (E134). It reads committed trees only, so
with the default head a working tree with uncommitted tracked changes is refused (exit 2, IN-3).
Nothing is built or run.

The text report lists rows by class, most reviewable first: silenced, dropped,
modified-assertive, modified-input, modified-structural, new, then support-affected (D24).
Support-affected rows are collapsed to one line per test target, with the count and a summary of
causes, followed once by that target's cause list; other rows in that target name its causes by
count instead of repeating them. The IN-6 warning names the first three unclassified paths,
and another one the first three changed files outside the package (E137).
`--all` affects the text report only: it lists support-affected rows one by one and adds the
unchanged rows. The JSON report always carries every row and the full warning text.

Targets come from each revision's manifest, parsed with SwiftSyntax and never run (D19): the
`Package@swift-<version>.swift` SwiftPM would pick for Swift 6.4, else `Package.swift`, named
in the header. A test target's `path:`, `exclude:` and `resources:` (`.copy` / `.process`) are
honoured: excluded and resource paths inside it are its resources or snapshots, never
inventoried, and a change to one marks the target. A regular target only test targets depend
on (and no product names) is test-support (SW-10); when no product or executable target
identifies the code under test, or `products:` is not static, that is not inferred and the
header says so. When the manifest is not static (variables, `sources:`, computed target lists),
the SwiftPM convention is used and the header says so; both revisions' layout lines are shown,
prefixed `base:` / `head:` when they differ. Symbolic links, including links to directories,
are followed within the commit (D20); paths that are not UTF-8 are spelled with octal escapes,
listed, and never inventoried (D22). The text header starts with the tool and profile versions
(RP-1).

Exit codes (RP-8): 0 when the report was written, whatever it found; 2 for a usage error
(including a `--base` / `--head` that is empty or names no commit; the message names the
option), no base to compare with (as in a copy made with `git clone --depth 1`), a git error, a dirty tree with the default head, or a package path with no
`Package.swift` at either revision (D23). `--help` and `--version` exit 0.

## Licence

[MIT](LICENSE).
