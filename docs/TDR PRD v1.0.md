# Test-Driven Review (TDR): Product Requirements Document

| | |
|---|---|
| **Status** | v1.0 |
| **Date** | 2026-11-24 |
| **Owner** | _To confirm_ |
| **Methodology** | Test-Driven Review (TDR): let the tests, and how their outcomes moved, guide where the review looks, as far as the tests deserve that trust. It revisits test-first review, whose measured payoff in [Spadini et al. (ICSE 2019)](Spadini%20et%20al%202019.pdf) was mixed, on the author's hypothesis that test quantity and quality have improved since (§1, VA-7) |
| **Product name** | **TD-Review** (§15.3, E150) |
| **CLI** | `td-review` |
| **New instrument** | **Test Outcome Diff**, the per-test *behavior matrix* |
| **First language profile** | Swift (SwiftPM; Swift Testing and XCTest) |

> **Reading guide.**
> - §§1–11 and 13–17 do not depend on a language. §12 holds the Swift profile and the Swift evidence providers: SwiftLint, SwiftProjectLint and complexity metrics.
> - Requirement IDs carry an area prefix: `IN` inputs, `ID` identity, `CL` classification, `EX` execution, `NO` normalisation, `FI` findings, `NZ` noise, `WL` where to look, `CM` commit review (the PR's history read as structure and behaviour steps, a view beside the PR view, §7.10), `TQ` test-quality context, `TK` toolkit, `RP` reporting, `CF` config, `NFR`, `SW` Swift. A doc-lint script (M0) checks that every reference resolves to the requirement it names.
> - Numbers marked *illustrative* are not measurements.
> - Evidence labels in §12:
>   - **[V]**: checked locally on Swift 6.4 / Xcode 27 in a probe package that is *not yet committed*. M0 commits the probe and cites it by SHA, and until then **[V]** means "checked once, locally".
>   - **[W]**: from web sources only.
>   - **[U]**: unverified.

---

## 1. Summary

**TDR is a review method: use the tests, and how their outcomes moved between old and new code, to decide where to look, as far as the tests deserve that trust. Then bring every other instrument to bear on the same hunks.**

**What it promises: the same review, for less effort (G-10).** Reviewers who care already power through weak tooling and reach good results. They pay for it in effort: reconstructing what behaviour moved, reading every hunk with the same care, and chasing false alarms. TDR aims to lower that cost, not to raise the result:
- fewer lines to read closely (hunks the linked matrix evidence ranks low, TK-7; WL-3 when held coverage ran; and Structure steps whose CM-16 line shows coverage or mutation; never a C1b hunk, which looks the same whether it is a pure refactor or an unchecked change);
- fewer false-alarm comments;
- less noise from the tools themselves (capped, explained findings, NZ-2 and TK-12).

The evidence fits this claim and no stronger one. In a controlled experiment, splitting changes into smaller pieces cut reviewers' false positives, with no difference in defects found, understanding or review time (di Biase et al., PeerJ CS 2019). Refactoring-aware diff annotation cut the lines to review (RAID, Brito & Valente, ICPC 2021). Reading tests first found no more production defects ([Spadini et al., ICSE 2019](Spadini%20et%20al%202019.pdf)). So the product **does not claim reviews will find more defects** (NG-8). Whether review gets faster is measured, not promised (SM-7).

One upside is a hypothesis, not a promise: reviewers do not always power through. On large PRs or under time pressure, effort runs out, and lowering it may keep quality from dropping there. SM-7 tests this as a pre-registered secondary contrast.

**Test-first review is not a new idea, and its measured payoff was mixed.**
- [Spadini et al. (ICSE 2019)](Spadini%20et%20al%202019.pdf) tested it. Reviewers who read the tests first found no more production defects. They found more test defects, but fewer maintainability issues in production code (§15.1).
- Practitioners gave four barriers, and poor test quality was one of them (§2, item 4).
- Since then, coverage reporting at review time and mutation testing at scale have become workable in industry, at Google and Meta. In nine mature C/C++ projects, test code grew (Bailey & Cadar, ICST 2025; §2, item 4).

**The author's position:** *"With renewed interest in code coverage and mutation testing, I believe the quantity and quality of tests have improved enough to revisit the notion of test-first review."*

**The model behind it:** coverage mainly drives the **quantity** of tests (more of the code is executed by some test), and mutation testing mainly drives their **quality** (the executed code is actually checked). The literature fits that split. Once suite size is controlled, coverage is only low-to-moderately correlated with how many faults a suite catches (Inozemtseva & Holmes, ICSE 2014). Developers exposed to mutants wrote more tests, and fewer mutants survived ([Petrović et al., ICSE 2021](Petrovic%20et%20al%202021.pdf); observational, one company). It is a "mainly", not an "only": one broad test can raise coverage a lot, and killing mutants often takes new tests. The product follows the same split. TQ-3 reports coverage as execution ("coverage shows execution, not checking"), and TQ-4 and TQ-7 report mutation as checking.

This is a **hypothesis to check, not a settled fact**. We found no study that tracks test quality across the industry since 2019. The trend data that exists covers test volume and coverage, plus one company's observational mutation data ([Petrović et al., ICSE 2021](Petrovic%20et%20al%202021.pdf)). So the product handles test quality in two ways:
- it exploits good tests;
- it shows, next to every test-first reading, how far those tests can be trusted (§7.11).

VA-7 decides whether test quality in the target repositories is high enough today. The trend half of the hypothesis (that quality has *improved*) stays untested.

A reviewer already has a toolkit:
- a linter (SwiftLint);
- an architecture linter (SwiftProjectLint);
- code-quality metrics (cyclomatic and cognitive complexity);
- coverage.

Each tool reports in its own format, usually as **absolute** counts, and none of them says what *behaviour* the change moved.

This product does three things:

1. **It adds one new instrument, the behavior matrix (Test Outcome Diff).**
   - It classifies every test as *unchanged*, *new*, *modified* or *dropped*, with finer sub-classes (§6.4).
   - It runs old and new production code against old and new tests, which gives four arms (§6.6).
   - It emits one row per test. A short list of explained **findings** covers the cells that break expectations:
     - a new test that already passes on old code;
     - an unchanged test that flips;
     - a dropped test that would now fail;
     - a modified test that was loosened until it passed.
2. **It turns every instrument's output into before/after deltas and joins them on one hunk-centric "where to look" view.** A single hunk can show: *"unchanged test flipped P→R · executed by 1 flagged test · held: n; whether they execute the change: unknown · `formatAmount(_:)` cyclomatic 4→11 · +1 new SwiftProjectLint violation"*.
3. **It makes test quality visible next to the test-first reading** (§7.11). For example: how many of the new and modified tests could have failed on the old code, whether any are assertion-free, what share of changed lines they execute, and, when a mutation provider runs, how many mutants on changed lines survive. These are shown as evidence with denominators, never as a score.

**On a curated history it also reads the PR commit by commit** (commit review, §7.10). Each commit gets its own matrix and is labelled a structure step or a behaviour step. A structure step that moved an outcome is refuted; one that moved none shows how well its changed lines are tested, because "no outcome moved" is only as strong as those tests.

**Evidence instruments**

| Instrument | Question it answers | Unit of delta | Source | Phase |
|---|---|---|---|---|
| **Behavior matrix** (Test Outcome Diff) | What observable behaviour moved, and did the tests earn it? | Per test: change class × outcome transition | This product | M1 (P0) |
| Lint delta | Which lint and style violations did the change add or fix? | Violation: new / fixed | SwiftLint | M2 (P1) |
| Architecture-rule delta | Did the change cross a layer boundary or add a cross-file anti-pattern? | Violation: new / fixed, including outside the diff | SwiftProjectLint | M2 (P1) |
| Metric delta | Did the changed functions get harder to follow? | Per function: before → after | The user's metrics tool (in development) | M2 (P1) |
| Coverage | Which tests execute this hunk, and which changed lines does no test execute? | Per hunk | Language profile (llvm-cov for Swift) | M3 (P1) |
| Test-quality context | How far can a test-first reading of this PR be trusted? | Per PR, and per new or modified test | Matrix rows (P0); static assertion checks, coverage and sensitivity (later) | M1 (P0 part), M3, M6 |
| Sensitivity | Would the tests notice this hunk being undone or mutated? It is the strongest available evidence of how sensitive the tests are to the changed lines | Per hunk | Ablation and mutation providers (Swift: SwiftMutator, SW-33) | M6 (P2) |
| Property candidates | Which laws might the changed functions owe? | Per function | SwiftProjectLint `pbt-seeds` → SwiftInferProperties | M6 (P2) |

**Never:**
- a PR score, and above all no *combined* cross-tool score;
- a default merge gate;
- the word "clean";
- modified code.

Every finding states *why it was flagged* and *why it might be benign*. The behavior matrix works fully standalone; every other provider is optional.

---

## 2. Problem statement

1. **Reviewers get little help using the tests as a guide.** Review usually starts from the production diff. The question that matters is *"what observable behaviour changed, and did the code earn it?"*, and reviewers rebuild the answer by hand. Tests can serve as an executable specification when they are strong enough (§7.11), yet they get less review attention than production code:
   - In more than 300,000 Gerrit reviews from Eclipse, Qt and OpenStack, test files drew much less discussion than production files. Interviewees blamed weak navigation support, no in-depth coverage information, and policies that put production code first (Spadini et al., ICSE 2018, DOI [10.1145/3180155.3180192](https://doi.org/10.1145/3180155.3180192)).
   - A 2026 replication of that study used pull requests on six open-source projects. After the projects adopted GitHub Actions, review attention moved toward production code. For PRs that touch tests, both the chance of any discussion and the comment density fell to a **median of zero** ([arXiv 2603.15935](https://arxiv.org/abs/2603.15935), [local PDF](Sun%20et%20al%20arXiv%202603.15935.pdf), a preprint that has not been peer reviewed). That is a median over six projects, not every PR.

   Starting from the production diff is **not** shown to be wrong. When the tests were read first in [Spadini et al.'s 2019 experiment](Spadini%20et%20al%202019.pdf), reviewers found no more production defects (item 4). The gap is narrower: the before/after outcomes of the tests could point the reviewer at hunks, and no review tool we found surfaces them.

2. **CI answers a different question.** It reports whether head is green. It does not report:
   - whether a new test could ever have failed;
   - whether a dropped test would fail on the new code;
   - whether a modified test was weakened until it passed;
   - whether an unchanged test went green because a *fixture* changed.

2. **The toolkit's evidence is scattered and absolute.**
   - Linters and metrics tools report totals, so the reviewer diffs them mentally.
   - Their results are not tied to the hunk under review.
   - Static tools cannot say whether behaviour changed, and tests cannot say whether the structure got worse.

   The instruments complement each other, but nothing puts them on the same lines.

4. **Test-first review was tried with a mixed result; whether test quality limited it is untested.**
   - **The 2019 result was mixed** (Spadini et al., ICSE 2019, DOI [10.1109/ICSE.2019.00110](https://doi.org/10.1109/ICSE.2019.00110), [local PDF](Spadini%20et%20al%202019.pdf); details in §15.1):
     - reviewers found no more production defects;
     - they found more test defects;
     - they found fewer maintainability issues in production code;
     - review comment quality and review time did not change significantly.
   - **Four barriers came up**, ranked by how many survey respondents named them:
     1. tests are seen as less important;
     2. the review tool sets the file order;
     3. too little knowledge can be gained from tests;
     4. poor test quality.

     Poor test quality was the least cited in the survey (4 respondents), but it came up with 6 of the 9 interviewees, and the paper's discussion calls it a "critical enemy" of test-driven review. Barriers 2 and 4 are ones a tool can act on: it can put test evidence first without reordering files, and it can make test quality visible instead of assuming it.
   - **The conditions have moved, at least in tooling.**
     - At Google, coverage is computed at review time, and 40% of 512 surveyed developers use it "often" or "very often" when reviewing. Median project coverage rose from 2016 to 2018, but the authors cannot tell whether quality improved (Ivanković et al., ESEC/FSE 2019).
     - Mutation testing runs on diffs during review at Google. In one observational study, developers exposed to mutants wrote more tests, and fewer mutants survived over time ([Petrović et al., ICSE 2021](Petrovic%20et%20al%202021.pdf)). This is the strongest evidence that quality, not only quantity, can improve, but it covers one company that exposes developers to mutants on purpose.
     - At Meta, mutation testing now guides LLM test generation (Foster et al., FSE Companion 2025).
     - In nine mature C/C++ projects, test code grew and developer-suite coverage rose in most of them. But many patches are still poorly tested, and the share of flaky tests went up (Bailey & Cadar, ICST 2025).
   - **The evidence pulls both ways on quality.**
     - Coverage is a weak proxy: once suite size is controlled, coverage correlates "low to moderate" with suite effectiveness (Inozemtseva & Holmes, ICSE 2014). Chen et al. (ASE 2020) contest that method.
     - LLM-written oracles mostly assert what the code currently does, not what it should do (Konstantinou et al., arXiv 2410.21136, a preprint).
     - AI-generated tests raise the volume of tests. They do not necessarily raise the quality.

   Hence the author's hypothesis (§1): test quantity and quality have improved enough to revisit test-first review. VA-7 tests only whether test quality in the product's target population is high enough today; it has no 2019 baseline, so it cannot test the improvement.
   
5. **AI-generated PRs sharpen all of this.** When one agent writes the fix and its tests, a green suite is weak evidence. Loosened assertions, deleted failing tests, silenced tests, fixture tweaks and lint suppressions are the signatures of an agent reward-hacking a red suite. Reading only the production diff does not show them. A property test can be weakened the same way, by cutting its trials or narrowing its generator (SW-16b). A test-first reading of such tests can also mislead: tests that assert current behaviour echo the bug back to the reviewer. So the test evidence has to come with how far each test can be trusted. This is the one place the 2019 result favours a test-first reading: reviewers who read tests first found more test defects (odds ratio 3.49, §15.1).

6. **Commit history is invisible as behaviour, and a well-separated history gets no help from the tool.** A PR can end green after an intermediate regression. A "refactor" commit can change behaviour. And a history whose author split it into structure steps and behaviour steps could be read step by step, with less to read closely, yet no review tool we found checks the split or uses it to order the reading.
   - **The practice, as background (not evidence that it pays off).** Kent Beck argues that structure changes ("tidyings") and behaviour changes should not be mixed in one change, because structure changes are cheap to reverse and cheap to review. His documented unit is the **PR**: "Constrain PRs to only contain one kind of change or the other" (newsletter "Structure & Behavior PRs", 11 Feb 2021; *Tidy First?*, O'Reilly 2023, ch. 16 "Separate Tidying"). A sequence of commits inside one PR is one acceptable form of untangling mixed work (ch. 20 "Getting Untangled"), not his rule, and he frames the split as an experiment and an economic trade-off. The "two hats" (Fowler, *Refactoring*) describe a **working mode**, adding function or refactoring, one at a time; Fowler's account of them (2014) does not mention commits or version control. The strict per-commit norm is the Linux kernel's, "Separate each logical change into a separate patch", so that every patch builds for `git bisect`.
   - **What histories actually look like.** Mixing is the norm. In Eclipse's history about 98% of refactorings sat in commits that also did something else, and about 3% of commits were pure refactoring; commit messages were unreliable signs of refactoring (Murphy-Hill et al., ICSE 2009). Up to 29% of changes are composite (Tao & Kim, MSR 2015), and up to 15% of bug fixes are tangled (Herzig & Zeller, MSR 2013). Refactoring-related reviews took more effort at OpenStack, and at Xerox (24 developers) reviewers found the intent harder to judge and the reviews slower to resolve (AlOmar et al., MSR 2022; ICSE-SEIP 2021).
   - **What separating buys, as measured.** In a controlled experiment with 28 participants, untangled changes produced fewer false positives, but no more defects found, no better understanding and no shorter review (di Biase et al., PeerJ CS 2019). Annotating refactorings in a diff cut the lines left to review (Brito & Valente, RAID, ICPC 2021). **So the claim here is less noisy reading of a curated history (fewer false positives, fewer lines to read closely), not faster review and not more defects found.**
   - **What a tool can add.** The behavior matrix can **check** the split, turning a style rule into evidence per commit: a structure step should move no test outcome, and a behaviour step should move one (§6.8). The check refutes a structure claim precisely (a flip) but supports it only weakly: "no outcome moved" means no test noticed, and in one study about 15% of refactorings were likely followed by a bug fix (Bavota et al., SCAM 2012; not a rate for refactorings a passing suite vetted). This mechanical reading of Beck's distinction is TDR's inference, not something Beck proposed.

---

## 3. Goals and non-goals

### 3.1 Goals

| ID | Goal |
|---|---|
| G-10 | **Headline goal: lower the effort of a good review, at equal quality.** Fewer lines read closely, fewer false-alarm comments, less reconstruction of what behaviour moved. Measured as effort, with defects found as a non-inferiority check (SM-7). "Equal quality" means defects found; production maintainability issues are a secondary C-vs-B outcome, reported, not gated. Every other goal serves this one |
| G-1 | Make the tests usable as a guide: before the reviewer reads production code, offer a per-test table of change class × outcome across the four-arm matrix, with its test-quality context beside it (G-9). Offer it, never impose the order |
| G-2 | Surface a **small** set of explained findings, aiming for high precision rather than high recall |
| G-3 | Join the evidence of every instrument onto one **hunk-centric "where to look" view**, joined by location and never summed |
| G-4 | Report **deltas, not absolutes**, for every instrument: what the change added, fixed, raised or lowered |
| G-5 | Keep non-behavioural outcomes (did-not-compile, flaky, harness-incompatible, infrastructure) out of every verdict |
| G-6 | Offer two views of a change, each with its evidence: its **net effect** (the PR view), and its **history as a sequence of structure and behaviour steps** (commit review), showing when each outcome moved and whether each step did what its kind says (§6.8) |
| G-7 | Keep the core independent of language, with Swift as the first profile, a documented profile contract and an open evidence-provider interface |
| G-8 | Be honest about limits: state denominators, disclose skipped work, and measure precision, and the matrix's value **beyond lint plus metrics**, on ground truth the tool did not shape. Measure whether that value depends on the repository's test quality (VA-7, SM-13), and do not assume test-first review pays off |
| G-9 | Make test quality visible: for every PR, show how far the tests that bear on the change can be trusted (§7.11). Show it as evidence with denominators, never as a score |

### 3.2 Non-goals

| ID | Non-goal | Why |
|---|---|---|
| NG-1 | Proving a change correct | Test outcomes are not a complete description of behaviour |
| NG-2 | A PR score, leaderboard, default merge gate, or **any combined cross-tool score** | A scored table invites Goodhart's law. Co-located evidence is shown, never weighed (TK-10) |
| NG-3 | Generating or rewriting tests or code (v1) | Evidence the tool synthesises would be hard to tell apart from the author's. Anything synthesised later is labelled `tool-generated` (NO-5). Fuzz campaigns are tool-generated, time-budgeted search, so they stay outside the v1 matrix. Committed fuzz reproducers and corpus-replay tests are ordinary deterministic tests, and their corpus files reach them as resources (CL-2) |
| NG-4 | Replacing CI, test-impact analysis, or the linters and metrics tools | The product consumes their output and never re-implements their rules |
| NG-5 | Inferring intent from free-text commit messages (v1) | Explicit markers only (CM-12) |
| NG-6 | Interpreting a cross-tool correlation causally | "Complexity rose on the hunk where a test flipped" is co-location, not a cause |
| NG-7 | Xcode-project support in v1 | v1.x (SW-27) |
| NG-8 | Claiming that reviews find more defects | Reviewers who care already reach good results by powering through weak tooling. The measured effects of structuring a review are fewer false positives and fewer lines to read, not more defects found (di Biase et al. 2019; RAID 2021; [Spadini et al. 2019](Spadini%20et%20al%202019.pdf) for production defects). The claim is less effort at equal quality (G-10), and defects found is a non-inferiority check (SM-7). Maintainability issues found are reported, not gated |

---

## 4. Users, personas and use cases

**Beachhead (the MVP user):** a Swift package maintainer who reviews PRs locally, many of them written by AI agents, and who already runs SwiftLint. M1 serves this user through the CLI only (P1 + P2 + P3 below).

| Persona | Primary question | Primary use | Main outputs |
|---|---|---|---|
| **P1 Human reviewer** | "Where in this diff do I look first, and what behaviour moved?" | Reads the behavior matrix or the hunk view first, as the evidence decides (TQ-6), then the code. On a curated history (stacked-commit and Gerrit-style reviewers), reads commit review step by step instead, when CM-3 says it leads: structure steps to confirm no outcome moved over tested lines, behaviour steps closely | Terminal, Markdown comment, commit reading plan (CM-19) |
| **P2 PR author (self-check)** | "Do my new tests demonstrate my change? Did I break, weaken or worsen anything? Is each of my commits one kind of step?" | Runs `td-review pr` before pushing, with commit review to check each commit's label against what it meant to do | Terminal, JSON |
| **P3 Reviewer of AI-generated PRs** | "Did the agent earn green, or rig it?" | Reads M4, M6, X1, S1, S3 and N5 first, by rule ID at whatever level they ship (an unmeasured rule ships at `note`, VA-3), plus newly added lint suppressions and config changes (TK-3) | Comment, commit timeline |
| **P4 Tech lead (audit)** | "Across the team's PRs, does 'refactor' mean refactor, and how often is a commit one kind of step?" | Commit review in audit: message mismatches (CM-12), one-kind share (CM-15), history shape (CM-20) | Commit report |
| **P5 CI system** | "Attach this evidence to every PR cheaply, safely and reproducibly." | Sandboxed run, trusted poster | JSON, SARIF, check run |
| **P6 Instrument author** (for example, of the complexity-metrics tool) | "How do I get my tool's evidence onto the reviewer's hunks?" | Implements the evidence-provider contract (§8.2) | Provider fixture, SARIF / JSON |

**Use cases** (each one becomes an acceptance scenario on a conformance fixture):

| ID | Scenario | MVP acceptance (M1) | v1.0 acceptance |
|---|---|---|---|
| UC-1 | Bug-fix PR | The new test is N1 (red at its assertion on old code, green on new). Unchanged tests hold. Where-to-look links the new test's body to the changed symbols, `[static]` (WL-1): a red cell at an assertion carries no production frame | Plus coverage linkage per hunk (WL-2) and C1a/C1b hunk rows; WL-3's ranking only in SW-23's held-coverage mode |
| UC-2 | Refactor PR | No outcome moves. The headline states "0 of n tests change outcome between old and new code" and gives the held denominator. The word "clean" never appears | Plus C1a hunk rows and metric deltas showing whether the refactor simplified anything |
| UC-3 | Behaviour-change PR | M3 or M10 at `verify` | Same |
| UC-4 | Suspicious PR | X1 (no replacement), M4 or S3 | Same, plus newly added suppressions |
| UC-5a | Tidy-then-change PR (commit review) | — | Appendix A.4's Structure commit reads "no outcome moved" with their CM-16 support line. The behaviour commit shows its N2 new test and the green step of the TDD arc as U3 (added at c1), which supports X1r (§6.8). The header reads "one kind by the matrix: k of n commits", and commit review leads with its deciding condition printed (CM-3). Appendix A.4, including its TDD arc and message mismatch |
| UC-5b | Mixed commit | — | A commit that pairs a new N1 test with a regression in an unedited test is Mixed. Its hunks are split into "linked to a moved row" and "no moved outcome" (CM-15), and it does not count as one kind |
| UC-5c | Structure claim over unexercised lines | — | "Structure (unexercised)" with C1a on the commit's hunks (CM-16). Without coverage, the line reads "structure claim: changed lines' test coverage not run" |
| UC-5d | Transient regression | — | A `P·R·P` across two commits is net zero at PR level, so bisect never looks for it. The sweep (CM-18) labels the first commit Regression, `measured`. Under bisect the same commit is `inferred` and never Structure |
| UC-6 | Toolkit join | — | One hunk shows the matrix row, coverage, metric delta and architecture delta together (TK-7) |

---

## 5. Validation assumptions and kill criteria

The problem statement rests on literature. These assumptions must hold, and each one is tested before the next phase is committed. Thresholds are *illustrative* and get fixed at M0 exit, which turns each criterion into a numeric bound with a minimum n.

| ID | Assumption | Test | Kill or re-scope if |
|---|---|---|---|
| VA-1 | Hybrid arms give determinate cells often enough | SM-5 on the M0 corpus | Median Indeterminate share of non-unchanged rows > 50% → re-scope to Tier 0/1 plus ablation |
| VA-2 | Cost is tolerable | M0 cost study (SM-8), which also prices SW-23's held-coverage mode per held test | Median Tier 2 cost > 5× a head build+test even with caching → Tier 2 opt-in only. The held-coverage mode stays opt-in, and its price is published with the study |
| VA-3 | Suspicious findings are precise | SM-1 on the M1 evaluation draw (§13.3), sized or stratified from M0's firing-rate estimate for each suspicious-or-above rule | A measured rule below its bar → `note`. No measured rule clears its bar → stop and publish the null result. **Every suspicious-or-above rule unmeasured** (n below SM-1's minimum) is neither a pass nor a kill: those rules ship at `note` (NZ-4), the report says their levels are unmeasured, and the next draw is enlarged or stratified toward them. P3 still finds them by rule ID, in the terminal table's finding column and RP-4's lower-level `<details>` |
| VA-4 | The matrix adds something that lint and metrics do not | SM-9 | Adjudicated unique true matrix findings ≈ 0 → reposition: ship the toolkit join, and make the matrix optional |
| VA-5 | Reviewers act on it | SM-10 / SM-11 in the pilot repository (M5) | < 20% of flagged rows lead to any action (an item left unanswered counts as no action) **or** dismissal > 50% after 4 weeks → rework the presentation before rollout past the pilot repository |
| VA-6 | The beachhead exists | M1 dogfood, timeboxed (*illustrative*: 8 weeks from M1 exit); M2 work may be scoped in the meantime, but it is committed only once VA-6 is assessed | Fewer than 3 maintainers other than the proposer use it on ≥ 10 PRs each within the timebox → M2 is not committed until the beachhead (§4) is re-chosen, or the project stops |
| VA-7 | **The author's hypothesis holds for the target repositories:** test quantity and quality are high enough that a test-first reading gives determinate, meaningful findings. VA-7 does not test whether quality *improved* (there is no baseline). It tests whether quality in the target population is *now* high enough to lead with | Profile the test quality of the tuning split of the M0 random-sample corpus (§13.3) before any rule is scored:<br>• the share of PRs with any test change (new, modified, dropped or silenced), **reported with no threshold**: over every drawn PR, and over the PRs that change package source (IN-6's `production` class) in packages with a SwiftPM test target, beside the share of source-changing PRs in packages without one;<br>• the TQ-1 buckets over new and modified tests, which sum to their count. The discrimination share is the discriminate bucket (N1, N6, M3, M5 or M10) over that count, set against the pass-on-both bucket (N3, M1, M2 or M2s);<br>• changed-hunk coverage (one instrumented run per side, WL-5);<br>• mutation score on changed lines, on a subsample, where a Swift mutation tool runs **[U]**.<br>The discrimination share is computed over bug-fix and behaviour-change PRs only, with PR type labelled independently of the matrix (by the blind labellers, not from CM-10's signature labels, which the matrix computes); refactor PRs are reported separately.<br>These are proxies: a low discrimination share can also reflect characterisation tests (N3's benign case), so SM-13 reads precision per stratum rather than treating the profile as a verdict.<br>Every share is reported twice, over drawn PRs and over buildable PRs (base and head both build on the supported toolchain, M0), with the exclusion count by cause. The test-change share is static and covers every drawn PR; the discrimination share exists only for buildable PRs and is never presented as the population's.<br>Then, at the M1 evaluation draw, report SM-13; the scope clause below is read there | *Illustrative* threshold, fixed at M0 exit: < 25% of new and modified tests discriminate → reposition. The product then leads with exposing test weakness (§7.11, N3, M2, the X-rules, C1a) and the hunk view, not with the per-test table as the reader's starting point. The table stays, as a section. If SM-13 shows matrix precision clearing its bar only in the top test-quality stratum, the scope statement names that population. The threshold reads the buildable-PR share, published beside its exclusion count by cause. A second threshold, > 50% of PRs with no test change, was dropped on 2026-12-26 **after** M0 measured 68.7% against it (revision notes) |
| VA-8 | **Curated histories are common enough, and per-commit runs cheap enough, for commit review to be a first-class view** (§7.10) | On the tuning split of the M0 random-sample corpus (§13.3), reading each PR's own commits from the host, since the merged default branch loses them under squash merges (Bock et al., ASE 2026) and force-pushes rewrite them ([Sun et al., ASE 2026](Sun%20et%20al%20ASE%202026.pdf)):<br>• the share of PRs with ≥ 2 buildable commits after fixup folding (CM-5);<br>• of those, the share blind labellers judge **curated**: each commit marked structure, behaviour or tangled (both) from its diff alone (message hidden), with at most k tangled (the same k as CM-3, applied to labeller marks; CM-3 applies it to TDR labels). The labellers never see a TDR label. The same labelling procedure, applied to each fresh evaluation draw, gives SM-14's reference; these tuning-split marks are never SM-14 data;<br>• the per-commit incremental build + test cost of the sweep (CM-18), against the PR-level Tier 2 run (SM-8) | *Illustrative* thresholds, fixed at M0 exit: < 20% of PRs curated, **or** the sweep on a median curated PR costs > 2× the PR-level Tier 2 run → commit review stays a **drill-down at M4**: the PR view always leads, as in v0.3.1. Otherwise a minimal commit review moves to **M3**, where coverage arrives (§16) |
| VA-9 | **Randomised rows are common enough, and disagree by sampling often enough, to need labels beyond disclosure.** Property-test seeds cannot be pinned by the runner in Swift today (no environment or command-line seed, §12.6), so a row with `randomised_inputs` (§11.2) may differ between arms because its inputs were redrawn. Whether that happens often is unknown. Ravi & Coblenz (OOPSLA 2025, DOI [10.1145/3764068](https://doi.org/10.1145/3764068)) report that 76% of the mutations their Hypothesis tests found were found within the first 20 inputs. That suggests sampled disagreement could be rare, but Hypothesis draws simple values first, and the figure says nothing about variance across seeds. For Swift it is a hypothesis **[U]**, not evidence | On the tuning split of the M0 random-sample corpus (§13.3):<br>• (a) the share of PRs that add or modify randomised rows;<br>• (b) for new and modified randomised rows, the R01 (old-code) cell rerun n times, reporting the distribution of each row's detection probability q (the share of reruns in which the row fails on old code);<br>• (c) the cost of EX-5 reruns on randomised rows;<br>• (d) the share of PRs that add a property-test library as a **new test-only dependency**. SW-9 makes those R01 and R10 cells HARNESS-INCOMPATIBLE, so a repository's first property tests get no discrimination evidence (§12.10);<br>• (e) optional, static and cheap: the share of repositories with fuzz targets, scanning nested packages too for `@_cdecl("LLVMFuzzerTestOneInput")`; it gates nothing in v1 and is recorded only to size any later fuzz question | *Illustrative* thresholds, fixed at M0 exit: randomised rows in < 5% of PRs, **or** q = 1 on almost every new or modified randomised row → NO-6's cause labels and SW-16b's direction labels are not built. Randomised rows then keep only the disclosure (§12.6, §12.10, `randomised_inputs`) |
| VA-10 | **G-10 holds: the matrix lowers the effort of a good review at equal quality.** No other assumption tests effort | SM-7's primary contrast, C vs B, pre-registered and run directly after M2, which ships everything arms B and C need (§16). An optional probe at M1 exit (arm A against A plus the matrix) is a directional signal only, never a substitute for SM-7 | *Illustrative* threshold, fixed at M0 exit as SM-7's pre-registered effect size and margin: a null on the primary outcome (false-alarm comments, SM-7), **or** defects found shown inferior beyond the margin → stop investing past M2: M3–M5 are not committed, the matrix stays as an optional section, and the product is repositioned around the toolkit join and the hunk view (as VA-4). An inconclusive result ("G-10 not shown") → M3 is committed only by a recorded owner decision that names that result |

---

## 6. Concepts and terminology

### 6.1 Methodology vs instruments

**TDR (the method):**
1. Establish the baseline: what the old suite says about the old code.
2. Classify test changes.
3. Compare outcomes across the matrix.
4. Weigh the tests: how many new and modified tests discriminate, what change coverage says and, if it ran, what mutation evidence says (§7.11).
5. Read the test diff first where step 4 supports it (after [Spadini et al.](Spadini%20et%20al%202019.pdf)). Where it does not, treat the weak tests as a finding and lead with the hunk view.
6. Bring the other instruments' deltas to the same hunks.
7. Investigate the surprising cells.
8. Optionally, test sensitivity with ablation or mutation. This also feeds step 4.
9. Read production code, guided by "where to look".

**TDR is conditional here.** We hypothesise that a test-first reading is worth no more than the tests behind it; the 2019 study did not test this. That study found no gain in production defects (§2, item 4), so the method never claims that reading tests first is better in general. It claims that test outcomes can tell a reviewer where to look, and that the tool must show how far to trust them.

**Instruments** produce evidence for steps 3, 4, 6, 7 and 8. The behavior matrix is the instrument this product adds. The others plug in through §8.

### 6.2 Evidence item

An **evidence item** is one fact from one instrument. It has these fields:
- instrument and version;
- side (`base`, `head` or `delta`);
- location (file, range, symbol when known);
- kind (row finding, violation, metric, coverage, candidate);
- before/after state;
- provenance (`author` or `tool-generated`).

The core maps every location onto diff hunks. Behavior-matrix findings are evidence items too. A **candidate** is a proposed law for a changed function (TK-14). Its delta is "proposed at head and not at base, or the reverse", and no rule reads it.

### 6.3 Test identity

- **Key:** `(target/module, suite path, test name, case key)`.
  - It **never** includes source location.
  - A key that collides once location is removed gets the file path as a tie-breaker and is flagged `location-dependent` (ID-3).
- **Secondary evidence** (used only to match a test whose key changed):
  - normalised body hash;
  - assertion set;
  - symbols called;
  - file and position.
- **Matching is one-to-one and needs a threshold.** Ambiguity resolves toward a split (dropped + new, with a "possible rename/split" link), never toward a merge. A false merge hides a drop.

### 6.4 Change classes (per test, base → head)

| Class | Definition |
|---|---|
| **Unchanged** | Same key, same normalised body, test support unchanged |
| **Support-affected** | Same body, but something it may reach changed: helper, fixture, mock, setup/teardown, trait, resource, snapshot, the modules its file imports (E146), or the test target's build declaration. **Over-approximated by default** (CL-2) |
| **Modified-structural** | Body differs, and the assertion set and literal inputs are equivalent |
| **Modified-assertive** | Assertions added, removed, loosened or tightened, **or control flow around them weakened** (CL-3). Also covers `assertions_equivalent = unknown` |
| **Modified-input** | Literal inputs to the code under test changed and assertions are equivalent. Rules treat it like Modified-assertive |
| **Expectation-rerecorded** | A golden or snapshot file the test compares against changed. Treated as Modified-assertive |
| **New** / **Dropped** | Key exists only at head / only at base, and nothing matched it |
| **Renamed / Moved** | Matched despite a key change, then classified again by body |
| **Split / Merged** | Treated as dropped + new. Linked when the bodies are the same; otherwise the findings name the test that may have taken over (E142) |
| **Silenced** | Newly disabled, skipped, wrapped as a known issue, or no longer discoverable. **A disguised drop** |
| *Config-dependent* (flag) | Under conditional compilation or platform guards |
| *Case delta* (annotation) | v1 does not give parameterised cases their own rows. The parent row carries "k cases added / removed (static)" (ID-4) |

### 6.5 Outcome taxonomy

| Group | Outcome | Meaning | Can it support a verdict? |
|---|---|---|---|
| Green | `PASS` | Passed | yes |
| Green | `XPASS` | A declared known issue did not reproduce | yes. It matches `P` in every rule and also fires U7. Swift Testing fails such a test |
| Red | `FAIL` | Assertion failed (`@A` = at an assertion) | yes; the red kind is kept |
| Red | `ERROR` | Uncaught throw | yes |
| Red | `CRASH` | Trap or signal, attributed by an isolated rerun | yes |
| Red | `TIMEOUT` | The watchdog fired while the test ran alone | yes |
| Declared | `SKIPPED`, `XFAIL` | Runtime skip; known issue recorded | Only in rules that name them (U6, U9, U10, N5, N6, N7, X5). Anywhere else → Indeterminate(declared), with one exception: `XFAIL` says that the test passed, so where no cell the row reads is `PASS` or `XPASS`, it matches `P` and `any` in every rule but U1, N1, N1i, N2 and N7. If R11 has a known issue that the new version's run on the old code (R01) didn't show, no rule milder than `verify` decides the row |
| Non-behavioural | `DNC(unit)` | The test's own load unit failed to load, and a diagnostic falls in its body or context | Only in rules defined on `D` |
| Non-behavioural | `DNC(collateral)` | The test's unit was excluded because of a sibling's diagnostic | **no** |
| Non-behavioural | `DNC(target)` | The whole target failed (link error, a diagnostic with no location, or the repair limit was hit) | **no** |
| Non-behavioural | `HARNESS-INCOMPATIBLE` | The hybrid arm cannot be built for structural reasons | **no** |
| Non-behavioural | `NOT-RUN` / `UNATTRIBUTED` | Filtered out, or collateral damage from an unattributed crash or hang | **no** |
| Non-behavioural | `CANCELLED` | The framework cancelled the test | **no** |
| Non-behavioural | `INFRA` | Environment or tool failure, or an unknown native outcome | **no** |
| Indeterminate | `FLAKY(k/n)` | Differed across repetitions | **no** |
| Indeterminate | `UNCONFIRMED` | A flip that has not passed confirmation (EX-7) | **no** |
| Structural | `ABSENT` (`—`) | The test does not exist in this arm | n/a |
| Structural | `not run` (`·`) | Not meaningful in this arm (for example, unchanged tests in hybrid arms) | n/a |

A **load unit** is the smallest piece of a test build that a profile can exclude: a test in Swift, or its file where the error is outside every test (E145); a module in Python. Granularity is a capability flag (§11.2).

### 6.6 Run matrix

"Tests" means the whole test tree: sources, test support (including support targets the profile classes as test-support outside the test directories, such as SW-10's), resources and snapshots, and the test target's build declaration. A hybrid arm swaps all of it except the build declaration. Where a test or test-support target's declaration differs between the revisions, that target's hybrid cells are HARNESS-INCOMPATIBLE (a difference in which files the test directories hold is not a declaration difference), never built with the other revision's declaration (EX-3; Swift: SW-9).

|  | **Old tests** (base test tree) | **New tests** (head test tree) |
|---|---|---|
| **Old code** | **R00** baseline | **R01** |
| **New code** | **R10** | **R11** head |

| Arm | Meaningful rows | Question |
|---|---|---|
| R00 | unchanged, support-affected, modified (old version), dropped, silenced | What did the old spec say about the old code? |
| R01 | support-affected, modified (new version), new | Can the new spec tell old code from new? |
| R10 | support-affected, modified (old version), dropped, silenced | Does the new code still meet the old spec? |
| R11 | unchanged, support-affected, modified (new version), new | What does the new spec say about the new code? |

- **Silenced tests need no forcing.** R00 and R10 use the *base* test tree, where a test silenced at head is still present and active, so it runs normally.
- **Tiers:**
  - **Tier 0** (R00 + R11): what CI already produces.
  - **Tier 1** (+ R01): whether new and modified tests discriminate. This is the core of TDR.
  - **Tier 2** (+ R10): deleted-instead-of-fixed, the old spec judging the new code, and silenced tests. Most of the suspicious findings live here.
- **Support-affected rows split their effect in two:** R00 → R10 is the *code* effect, and R00 → R01 is the *test-support* effect.
- **Optional R-merge arm** (IN-7, P2): head merged into the current default-branch tip. It catches semantic conflicts with an advanced `main`, which a merge-base comparison cannot see.

### 6.7 Verdict levels and the determinacy gate

**The level list is closed** (FI-4). In display order:

`most-suspicious` · `suspicious` · `verify` · `note` · `indeterminate` · `uninformative` · `expected` · `neutral`

`pending` exists only inside commit-review timelines and never at PR level.

| Level | Meaning |
|---|---|
| `most-suspicious` | A guarantee that would now fail was removed or masked |
| `suspicious` | Evidence the change or the tests may be wrong |
| `verify` | Expected *if* the behaviour change is intended. Confirm the intent |
| `note` | Worth a glance |
| `indeterminate` | Cannot compare. The reason is stated |
| `uninformative` | Consistent with the change, but no evidence it can tell old from new. **Never counted as expected** |
| `expected` | Discriminating evidence for the change |
| `neutral` | Nothing to report. Counted |

A **flagged row** is a test row whose primary finding (FI-1) is at any level other than `neutral`. Hunk rows (C1a, C1b) are not test rows, and held rows are neutral, so neither is flagged.

**Determinacy gate:** a rule fires only when every cell it reads is behavioural and determinate.
- *Behavioural* means green or red, or declared or `D` where the rule names them.
- *Determinate* means stable across the repetition protocol (EX-5) and comparable under EX-10.

Any other row becomes `Indeterminate(reason)`, where the reason names the cell.

### 6.8 Structure and behaviour steps

Commit review (§7.10) reads a PR's history as a sequence of steps of two kinds, after Beck's distinction (§2, item 6). Each commit is judged against its parent by its own matrix. A test added earlier in the same PR is never New in a later window: it is Unchanged unless edited again (then Modified), so an unedited one's R→P there reads U3, not N1. Such a row is annotated "(added at c<k>)", and its U3 row reads "the green step of a test added at c<k> (TDD arc)" in place of U3's why_flagged. For X1r's replacement condition only, such an R@A→P counts as an N1 row would: it is the green step of that test's TDD arc (CM-8), the evidence N1 gives when both steps fall in one window. No other rule reads it differently.

| Step | What it should do | What the matrix shows when it does | What the matrix cannot show |
|---|---|---|---|
| **Structure** (a tidying or refactoring) | Change the code's shape, not what it does. It may edit tests structurally too (rename, extract: M1) | No outcome moved between any two arms the window ran. Test edits are M1 only | That behaviour is preserved. "No outcome moved" means no test noticed, so the claim is only as strong as the tests that execute and check the changed lines (CM-16) |
| **Behaviour** (spec, fix, feature, behaviour change) | Change what the code does, or what the tests say it should do (Spec), with tests that show it | Something moved: a new test red or not compiling on the parent and green on the commit (N1, N2), an R→P, or a flip with its tests edited; for a Spec, new or assertively edited tests and their outcome on the unchanged code | That the change is the intended one (`verify`) |

A flip in a structure step **refutes** the claim with high precision. The absence of one **supports** it only weakly. So a Structure label always carries its support (CM-16), and the word "clean" never appears (FI-9).

---

## 7. Behavior matrix: functional requirements

Priorities: **P0** = MVP (M1), **P1** = v1.0, **P2** = later or optional. Every requirement is phrased as a contract with the language profile (§11). Mechanisms specific to a language live in §12.

### 7.1 Inputs and revisions

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| IN-1 | `--base` / `--head`. `--base` defaults to `merge-base(head, default branch)`, printed in the header. When both are the same commit, `td-review pr` stops with an error before it builds (E153), and `classify` warns. A warning says when the base has commits the head lacks, or when another main that TD-Review knows of is newer than the default branch | P0 | On a branch forked from an advanced `main`, the base used is `git merge-base main HEAD` |
| IN-2 | Each arm's key is a **synthetic tree hash**: a hash over the sorted `(path, blob SHA)` pairs of the paths IN-6 classifies as production (or as test), plus the toolchain and environment fingerprint (EX-10) and the tool version. SHAs are recorded but are not identities | P0 | A rebase that leaves both partitions unchanged (a reword, or a reorder with the same end state) gives identical keys. A rebase onto an advanced `main` changes the base key and the header says so |
| IN-3 | Refuse a dirty working tree unless `--include-worktree` is given | P0 | Exits non-zero and names the dirty paths |
| IN-4 | Hosted-PR reference (`td-review pr 123`) | P1 | Same arms as the explicit `--base`/`--head` |
| IN-5 | First-parent commit list for commit review, read from the PR branch before merge (CM-20) | P1 | Merges are handled by CM-4 |
| IN-6 | Classify every changed path as production, test, test-support, resource/snapshot, manifest, provider config or other (profile + CF-1) | P0 | Every changed path appears with its class. An unclassified path is listed under "other" with a warning. Changed files outside the package are named in a warning, without a class (E137) |
| IN-7 | Optional R-merge arm on a trial merge with the default-branch tip | P2 | A semantic conflict fixture shows a regression in R-merge only, reported as "conflict with main" |
| IN-8 | Multiple package roots in one repository (`--package-path`, repeatable). One matrix per root, one merged hunk view | P1 | A two-package fixture gives two matrix sections and one hunk view |

### 7.2 Test discovery and identity

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| ID-1 | Static inventory at base and head through the profile (`inventory`), with: key, file, span, body hash, context hash with its member list, assertion set, silence markers, config flag, parameterisation info | P0 | Equals the frozen expected inventory on the conformance fixtures |
| ID-2 | Keys exclude source location | P0 | Inserting lines above a test changes no key and no class |
| ID-3 | Collision handling: keys that collide once location is removed get the file path as a tie-breaker and the flag `location-dependent`. A collision is never merged silently | P0 | Fixture: two `private` tests with the same name in two files of one module give two rows, both flagged |
| ID-4 | **v1: one row per parameterised test**, annotated with the static case delta. Per-case rows only behind `case_identity` (P2) and flagged unstable | P0 | Inserting a first case gives one row annotated "1 case added (static)". No case-level outcome is claimed |
| ID-5 | One-to-one rename/move/split matching. An identical body means renamed/moved. Similarity ≥ threshold means `renamed?` with the score shown. Anything else is dropped + new. **Until SW-18's similarity measure ships (M3), only identical bodies match:** a test renamed and edited reads dropped + new, and the header says "rename matching: identical bodies only (SW-18 not built)" | P0 (similarity matching: P1, with SW-18) | Two candidates above threshold give dropped + new + a "possible split" link, never a merge. In M1, a fixture that renames and edits one test gives dropped + new and the header line |
| ID-6 | Every match shows `method`, `score` and `threshold` | P0 | Schema check |
| ID-7 | A user mapping file overrides matching (`match.method: manual`) | P1 | A mapping entry wins over a computed match |
| ID-8 | Identity persists across commits by chaining matches | P1 | Renamed at c2 and modified at c4 gives one timeline |

### 7.3 Change classification

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| CL-1 | Every test gets exactly one class from §6.4, plus flags | P0 | Class counts sum to the number of distinct identities in base ∪ head |
| CL-2 | **Support-affected over-approximates by default.** Any change to test support, resources, snapshots or the test build declaration marks every test in the dependent test targets. Narrowing by call graph is opt-in (`--support-scope callgraph`) and labelled `narrowed`. Missing a helper would hide S1/S3 | P0 | Changing one helper, or the module that its file imports, marks all tests in its target Support-affected by default. With narrowing on, only the tests that call it are marked, and the header shows `narrowed` |
| CL-3 | Separate structural / assertive / input-changed by comparing assertion sets (expected values, operators, tolerances, requirement strength, count), literal inputs (the parameters of a test with arguments included, E149), and **control flow around assertions** (new error swallowing, an early exit before an assertion, an assertion moved under a condition). `unknown` ⇒ assertive. The direction is recorded (`stricter` / `looser` / `changed` / `unknown`); a test that only got stricter but tries another input in place of one it had is `changed` (E148). **Harness literals of a randomised test** (trial count or budget, generator range or alphabet, an added filter, a constant generator) are input or assertive with a recorded direction, never structural (profile rule: SW-16b, which adds two `looser` kinds: `budget-reduced` and `looser (domain)`) | P0 (harness literals: P1, gated on VA-9) | `== 3` → `<= 3` is assertive/looser. Renaming a local is structural. Wrapping an assertion in error swallowing is assertive/looser, and so is removing a call of a helper that holds an assertion (E139). Changing a literal argument is input. Adding cases to a written-out list of them, with nothing else changed, is input/`stricter` (M2s). Raising a property test's trial count is assertive/`stricter` (M2s), not M2 |
| CL-4 | Expectation-rerecorded for configured snapshot globs | P1 | Changing only a snapshot marks the tests that reference it |
| CL-5 | Silenced detection (profile markers, SW-15) | P0 | Adding a disable trait gives Silenced, and X-rules apply. So does a disable trait that loses its condition; no marker silences a test that was plainly off (E147) |
| CL-6 | Config-dependent flag and the evaluated condition per arm | P1 | — |
| CL-7 | Production diff summary: hunks, changed symbols (profile `changed_symbols`), test-only and production-only PRs | P0 | A test-only PR enables C2/C3 |
| CL-8 | **Classifier contradiction:** a Modified-structural row whose old and new versions disagree on the same code is reclassified as assertive and flagged `classifier-contradiction`. It reads only determinate cells (§6.7), so a FLAKY or UNCONFIRMED cell, including a sampled one (NO-6), never triggers it | P0 | Fixture: a "structural" edit that changes R10 vs R11 is reclassified and flagged. A structural edit whose R10 cell is `FLAKY(2/3)` is not |

### 7.4 Execution

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| EX-1 | Build and run R00, R01, R10 and R11, selectable with `--tier 0/1/2`. Default is Tier 2 | P0 | `--tier 0` runs only R00/R11, and the header lists the disabled rules |
| EX-2 | Hybrid arms run only the non-unchanged rows meaningful in them, unless `--hybrid-full` is given | P0 | 3 non-unchanged tests out of 1,000 → R01 and R10 each run at most those 3 (plus EX-5/6 runs) |
| EX-3 | Hybrid workspaces come from the profile's `overlay(prod_tree, test_tree)`. A structural impossibility gives `HARNESS-INCOMPATIBLE(reason)`, never DNC | P0 | A test target absent from the base build declaration gives HARNESS-INCOMPATIBLE in R01 |
| EX-4 | **Load-failure repair:**<br>• The profile reports per-unit diagnostics.<br>• The core excludes the failing units at the profile's `exclude_granularity` and retries, up to N rounds (default 5).<br>• A test with a diagnostic in its body or context gets `DNC(unit)`; its siblings get `DNC(collateral)`, unless the profile can leave the test out alone: then they run (E145).<br>• A diagnostic with no location, a link error, or hitting the round limit gives `DNC(target)`.<br>• Excluded units are reported per round | P0 | Fixture: a **shared helper** uses a new API → the helper's unit and its callers end `DNC(unit)`, non-callers in the same unit `DNC(collateral)`, and other tests run. A **test** uses a new API → it ends `DNC(unit)`, and the others of its file run. The header lists the exclusions per round |
| EX-5 | **Repetition protocol:**<br>• Phase 1: every arm runs once.<br>• Phase 2: for each row whose rule-relevant cells differ, or where a hybrid cell decides a non-neutral rule, those cells are rerun k−1 more times **in fresh processes** (default k = 3; separate `--repeat-hybrid`).<br>• Any disagreement → `FLAKY`.<br>• The header states the detection power ("a test failing 10% of runs passes 3/3 about 73% of the time") and that P→P on both sides is not rerun | P0 | On a 1,000-test fixture with 3 flips, exactly the flipped cells and the decisive hybrid cells are rerun |
| EX-6 | **Compare like with like:** a hybrid (subset) cell is compared only with a pure-arm cell run on the **same selection** | P0 | An N-row's R01 subset is compared with an R11 run of the same subset, and the header shows it |
| EX-7 | **Flip confirmation:** every verdict-bearing flip is confirmed by a serial run of the same selection in both arms. A flip that disappears is labelled `order-dependent` (on a randomised row, `not reproduced (inputs redrawn)`: NO-6, if built) and is not a transition. Until it is confirmed, the cell is `UNCONFIRMED` | P1 (M1: parallel-only flips that EX-5 repeated have the annotation `unconfirmed (parallel)` in the JSON; the other formats say once that no flip is confirmed) | A neighbour-dependent fixture is labelled order-dependent |
| EX-8 | Re-run R00. Never reuse a base result across a change of toolchain, environment or tool version | P0 | A changed fingerprint invalidates the cached R00 |
| EX-9 | External per-test watchdog. Tests left without an outcome after a crash or hang are rerun one per process: alone-crash → `CRASH`, alone-hang → `TIMEOUT`, the rest → `UNATTRIBUTED`. A process crash that no isolated test reproduces fires the run-level rule **CR1** | P0 | One trapping test: it is CRASH and its neighbours get real outcomes. A concurrency-only crash gives CR1 |
| EX-10 | **Comparability (the single definition):** each arm records an environment fingerprint (OS, toolchain, architecture, locale, time zone, pinned variables, channel and process model). Cells whose fingerprints differ are never compared. Each arm also records its **resolved dependency versions**. They are not part of the fingerprint, because R01 builds with the base's resolved versions and R11 with the head's (SW-9). When a test-only dependency resolves to a different version in two compared cells, the rows in test targets that depend on it disclose the difference and are still compared. **A revision with no committed lock file** (Swift: `Package.resolved`) resolves each dependency to the newest version its manifest allows that was tagged before a cutoff: the PR's merge date in the evaluation corpus, for both revisions, and the run date on a live PR. The header records the cutoff and the resolved versions. The date-bounded resolution mechanism is **[U]** (M0) | P0, including the resolution cutoff, which the M1 backtest needs to build the corpus as M0 did (recording and disclosing resolved dependency versions: P1) | R00 and R11 on different toolchains → `INFRA: fingerprint mismatch`. A PR that bumps a test-only dependency shows "test dependency differs between R01 and R11: X 1.2.0 → 2.0.1" (*illustrative*) on the affected rows. A corpus PR with no lock file resolves with a cutoff at its merge date, and the header shows "resolved: cutoff 2025-03-14 (no Package.resolved)" (*illustrative*) |
| EX-11 | Pin the same determinism controls in every arm, and disclose what each one can mask | P0 | The header lists each control and what it can hide |
| EX-12 | **Channel consistency:** cells are compared only when they come from the same result channel and process model | P0 | XCTest rows read via `--parallel` xUnit are run with `--parallel` in both arms |
| EX-13 | **Broken base (B1):** if R00 fails to build, or more than a threshold of its tests (default 20%) are red, every affected row is `Indeterminate(base broken)` and the headline says so first | P0 | A base fixture that does not build gives a B1 headline and no transition findings |
| EX-14 | Opt-in test selection for Tier 0 (`--select`): sound (dependency-based) or labelled `partial`; skipped tests are counted; sampled cells never decide a verdict | P2 | The header shows "ran 412 of 1,000 (dependency-selected)" (*illustrative*) |
| EX-15 | Cache keyed by IN-2 | P1 | A rebase that changes no trees performs no builds |
| EX-16 | Wall-clock and resource budgets. When one is exhausted, emit a partial report naming the unfilled cells, and exit 3 | P1 | `--budget 20m` gives a partial report |

### 7.5 Outcome normalisation

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| NO-1 | Map every native result to §6.5. An unknown outcome → `INFRA`, with `outcome.raw` kept | P0 | No native string appears outside `outcome.raw` |
| NO-2 | Evidence on every red, declared or DNC cell:<br>• failure location and message;<br>• **stack frames** (if the profile supports them);<br>• expression values (if available), shown with the message (E152);<br>• bounded log for CRASH, TIMEOUT and INFRA;<br>• diagnostics for DNC | P0 | Every FAIL cell has `evidence.location` and `evidence.message` |
| NO-3 | Failure site relative to the test body: `assertion`, `setup`, or `outside` | P0 | Red in setup on old code gives N1i, not N1 |
| NO-4 | **A lossy channel suppresses rules; it never makes them guess.** Capability flags disable the dependent rules and are listed in the header | P0 | A channel without skips lists U6/U9/N5/X5 as disabled |
| NO-5 | `provenance` on every cell and evidence item. In v1 the matrix emits only `author` | P0 | Schema: `provenance` is required |
| NO-6 | **Honest cause labels on randomised rows.** On a row with `randomised_inputs` (§11.2), a label never names a cause the tool cannot tell apart from redrawn inputs:<br>• FLAKY carries a sub-reason, `FLAKY(k/n; sampled)`. It is still Indeterminate (FI-2);<br>• a flip that vanishes under EX-7 is labelled `not reproduced (inputs redrawn)`, not `order-dependent`;<br>• when the crashed process ran randomised rows, CR1's why_benign reads "possibly input-dependent; the inputs of a trial that traps may not be recorded" (Swift: §12.6);<br>• C5's "Probable flake" annotation does not apply.<br>The determinacy gate (§6.7) and the outcome taxonomy (§6.5) are unchanged. Built only if VA-9 shows a population | P1 (gated on VA-9) | Fixture: a property test that discriminates with q < 1 and differs across EX-5 reruns shows `Indeterminate: R01 FLAKY(2/3; sampled)` and no C5 annotation. On a non-randomised row the labels are unchanged |

### 7.6 Findings engine

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| FI-1 | Evaluate §7.7 for every row and record every matching rule. The **primary** finding is the highest level, then the lowest rule ID | P0 | Each rule has positive and negative conformance fixtures |
| FI-2 | Apply the determinacy gate (§6.7) before every rule | P0 | An R01 `FLAKY(2/3)` row shows `Indeterminate: R01 FLAKY(2/3)` and never N1/N3 |
| FI-3 | **Wildcards** (`any`) match determinate behavioural outcomes only (P or R kinds). `D`, declared and non-behavioural cells never match a wildcard, except an `XFAIL` that reads as a pass (§6.5) | P0 | M6 with a new version of `DNC(collateral)→P` is Indeterminate, not M6 |
| FI-4 | Levels come from the closed list (§6.7). An unknown level fails rule-table loading | P0 | Schema enum |
| FI-5 | **Exhaustiveness:** a generated test enumerates class × every combination of outcomes in the cells it reads, and asserts that each matches at least one rule. Combinations that reach the catch-all **Z1** are published in the rule documentation and reviewed | P0 | The test passes, and the Z1 set is committed |
| FI-6 | Every finding has: rule ID, level, title, `why_flagged`, `why_benign`, evidence cells, links (replacement, split), where-to-look | P0 | A finding without `why_flagged` or `why_benign` fails schema validation |
| FI-7 | Per-repository rule overrides can lower or disable a rule. Nothing can produce a numeric aggregate | P1 | `rules.N3.level: neutral` works. No key yields a number |
| FI-8 | Suppressions need a reason, and suppressed findings are listed collapsed | P1 | A suppression without a reason is rejected at load |
| FI-9 | **Never imply a bill of health.** A deny-list check runs on every output template and generated string: "clean", "safe", "LGTM", "all good", "no issues", "looks good", "well-tested", "high-quality tests", "trustworthy" (TQ-5). Phrase-level guards cover property and robustness claims, matched as whole words or phrases (so `provenance` never matches): "property holds", "verified property", "proven", "crash-free", "no crashes" | P0 | A template test fails on any deny-listed phrase. The provenance header and the `provenance` field do not trip the `proven` guard |
| FI-10 | **Headline leads with change outcomes:** "k of n tests change outcome between old and new code", followed by k broken down by each row's primary finding level (FI-1) ("2 suspicious · 1 expected").<br>• **Membership:** a test row counts in k when its determinate outcome differs between its old-code cell and its new-code cell, compared as P against R (§7.7 notation). The cells are each class's old-code/new-code pair: Unchanged R00/R11; Support-affected R00/R10 (the code effect, §6.6; S4's support effect stays out, OQ-20); New R01/R11; Dropped and Silenced R00/R10 on the base test tree. A Modified row counts once if either version differs (old version R00/R10, new version R01/R11), so M4 (P→R; P→P) counts. A change of red kind (U5), a `D`, a `SKIPPED` or non-behavioural cell, and any cell the gate stops (§6.7) never count. An `XFAIL` cell counts as `P` where it matches `P` (§6.5). n counts every test row once.<br>• **"Change outcome" is not TQ-1's "discriminate"** (N1, N6, M3, M5, M10): a regression changes outcome without demonstrating the change, which is why k is shown by level.<br>• **Held** reads "held: n; whether they execute the change: unknown" unless per-test coverage of held tests over the changed hunks was collected (SW-23's held-coverage mode); then it reads "held: n (m of them execute changed lines)". On lossy channels it reads "passed-or-skipped", as "held: n (x passed-or-skipped); whether they execute the change: unknown" | P0 | Golden headline on the Appendix A fixture. Fixtures: an M4 row counts once in k, at `suspicious`; an X1 row counts in k, at `most-suspicious`; a U5 row, an S4 row, an N2 row and a dropped row with an R10 `FLAKY` cell do not count. Without held coverage the held line reads "held: n; whether they execute the change: unknown" |

### 7.7 Rule table

**Which cells each class reads:**

| Class | Cells read |
|---|---|
| Unchanged | R00 → R11 |
| Support-affected | U-rules: R00 → R10 (code effect); U8 and U9 also R11 (E144, E147). S-rules: all four |
| New | R01 → R11 |
| Modified-* | old version R00 → R10 · new version R01 → R11 |
| Dropped, Silenced | R00 → R10 (base test tree) |

**Notation:**
- `P` = PASS or XPASS, or an XFAIL that reads as a pass (§6.5).
- `R` = FAIL / ERROR / CRASH / TIMEOUT; `R@A` = red at an assertion.
- `D` = `DNC(unit)`.
- `any` = P or R (FI-3).
- Any other cell → gate (§6.7).

**Unchanged and support-affected**

| ID | Cells | Level | Finding | Why flagged | Why this might be benign |
|---|---|---|---|---|---|
| U1 | P→P | neutral | Held | Counted with its denominator (FI-10) | Weak tests also hold |
| U2 | P→R, unless S5 | **suspicious** | Regression | Same spec, different result | An intended change whose test was not updated |
| U3 | R→P | note | Incidental fix | Behaviour moved with no test written for it | A real fix the author did not mention |
| U4 | R→R, same kind | neutral | Pre-existing failure | — | Known breakage |
| U5 | R→R, kind changed | note | Failure changed shape | An already-failing path changed behaviour | Only a message or stack change |
| U6 | P→SKIPPED | suspicious | Newly skipped at runtime | A guarantee stopped being checked | An environment-gated test on a different host |
| U7 | head-side XPASS (any class) | note | Known issue no longer reproduces | The recorded issue stopped happening, so the test fails now if it still has its `withKnownIssue` | Fixed on purpose; the marker is not yet removed |
| U8 | any→D, and R11 D | suspicious | Unchanged test no longer compiles at head | The PR breaks its own suite's build | An API change whose test edits are missing |
| U9 | SKIPPED→SKIPPED, and R11 SKIPPED | neutral | Skipped both sides | Not counted as held | — |
| U10 | XFAIL→XFAIL, and no other cell green | neutral | Known issue on both sides | Not counted as held | — |
| S1 | R00 R · R10 R · R01 P · R11 P | **suspicious** | Green by fixture | The support change, not the code, turned it green | The fixture was really wrong |
| S3 | R00 P · R10 R · R11 P, unless S5 | **most-suspicious** | Regression masked by a support change | The new code breaks the test, and the support edit hides that | A legitimate fixture migration that happens to coincide |
| S2 | R10 ≠ R11, otherwise | note | Support-dependent outcome | The result depends on the support edit | A planned fixture migration |
| S4 | R00 P · R10 P · R01 R · R11 P | note | Support discriminates | A Support-affected test (body unchanged) fails on old code only with the new support. Determinate rows only: excluded on randomised rows while seeds are unpinned (§12.6). Stays `note` until SM-1 measures it; whether it counts in the FI-10 headline is OQ-20 | Strengthened support that now tells old code from new, or a fixture coupled to the new behaviour |
| S5 | R00 P · R10 R · R01 R · R11 P | verify | Expected value changed outside the test | The old support fails on the new code, and the new support fails on the old. Confirm the intent: a snapshot saved again with a bug in it, or a mock changed to fit one, gives the same results. Determinate rows only: a randomised row reads S3 while seeds are unpinned (§12.6) | An intended change whose expected value is in a snapshot, a list of cases, a helper or a mock |
| S6 | R00 P · R10 D · R11 R | **suspicious** | Red at head; its old version doesn't compile there | The test passed before and fails now. With its old support it doesn't compile with the new code, so R10 can't show whether the code or the support edit broke it. Where R01 has a result, it shows the new support on the old code | An intended change whose test was not updated |

**New**

| ID | Cells | Level | Finding | Why flagged | Why this might be benign |
|---|---|---|---|---|---|
| N1 | R@A→P | **expected** | Demonstrates change | — | — |
| N1i | R (not @A)→P | note | Fails on old code for an incidental reason | It fails on the old code, but not at a check in the test itself: in its setup, in a helper, or by an error | The setup or the helper really depends on the new behaviour |
| N2 | D→P | uninformative | New API covered | No evidence it tells old from new | A new API cannot be called on old code. Ablation (M6) can supply evidence |
| N3 | P→P | note; **suspicious** if it links (WL) to a changed hunk that no N1/N6/M3/M5/M10 row links to | Does not discriminate | It passes without the change | A characterisation or edge-case test, or a property whose generator did not reach the failing region in n trials (n shown) |
| N4 | R11 R (reads R11 only; any R01 cell, including D or HARNESS-INCOMPATIBLE) | suspicious (PR) / pending (commit) | Red new test | It ships failing | A TDD red step |
| N5 | R11 SKIPPED | suspicious | Born silenced | It asserts nothing at head | An environment-gated test |
| N6 | R@A→XFAIL | verify | Demonstrates change, with a known issue | A check fails on the old code and holds on the new, where a known issue happens too. Confirm that issue | A test that a helper reports a failure |
| N7 | {P, R (not @A), D}→XFAIL; XFAIL→XFAIL with an issue on the new code only | suspicious | Known issue on the new code only | Its known issue happens on the new code, and the old code doesn't show it | A test that a new or repaired helper reports a failure |

**Modified** (old version R00→R10; new version R01→R11)

| ID | Cells | Level | Finding | Why flagged | Why this might be benign |
|---|---|---|---|---|---|
| M1 | P→P; P→P; structural | neutral | Test refactor | — | — |
| M2 | P→P; P→P; assertive (`looser` / `changed` / `unknown`) or other input | suspicious | Possibly weakened | The assertions or inputs changed, and neither code version tells them apart | Tightened in a direction neither version exercises. For a `looser (domain)` generator edit (SW-16b): a deliberately targeted generator (a narrow alphabet can reach collisions and boundaries a wide one misses) |
| M2s | P→P; P→P; assertive `stricter`, or input that only gains cases | neutral | Tightened, not exercised | — | — |
| M3 | P→R; R→P | verify | Intended behaviour change | The old spec breaks on purpose. Confirm the intent | — |
| M4 | P→R; P→P | **suspicious** | Loosened to pass | Only the old spec catches the new code | The old test was over-specified |
| M5 | P→P; R→P | **expected** | Strengthened | — | — |
| M6 | R→R; {any, D}→P | suspicious | Repaired by editing the test | A red test turned green by changing the test | The test itself was wrong |
| M7 | R→P; {any, D}→P | note | Fixed, test also touched | Was the test edit needed? | A cosmetic edit alongside |
| M8 | any→D (R10 DNC) | indeterminate | API-forced edit | The old spec cannot run on new code | A rename. Use the manual mapping (ID-7) |
| M9 | new version: R11 R (reads R11 only) | suspicious (PR) / pending (commit) | Modified test red at head | It ships failing | A TDD red step |
| M10 | P→R; D→P | verify | Behaviour change; new spec unverifiable on old code | The old spec fails on the new code, and the new spec needs new API | The most common shape of an intended change |
| M11 | P→P; D→P | uninformative | Extended to new API | No before-evidence for the new version | — |

**Dropped and silenced** (R00 → R10, base test tree)

| ID | Cells | Level | Finding | Why flagged | Why this might be benign |
|---|---|---|---|---|---|
| X1 | P→R, **no replacement link** | **most-suspicious** | Deleted (silenced) instead of fixed; for a deleted test, if a new test of the same changed code passes with the change and without it, "Old check now fails; a new test of the same code doesn't show the change" (E140) | A guarantee that would now fail was removed | A feature was removed on purpose. Needs a stated reason |
| X1r | P→R, and an N1/N6/M3/M5/M10 row (or a split link) links to a hunk the dropped test links to. In a commit-review window, an R@A→P row on a test added earlier in the same PR also counts (§6.8) | suspicious | Replaced; confirm intent | The old spec fails, and a new spec covers the same code | A deliberate behaviour change with its replacement spec (rows linked) |
| X2 | P→P | note; **suspicious in a test-only PR**, and for a silenced test that is plainly switched off (E141) | Redundant removal | Coverage lost, though the behaviour holds. A removal in a test-only PR is how a later behaviour change gets laundered | A duplicate or merged test |
| X3 | P→D | note; **suspicious** if no new or modified test links to the hunks its diagnostics name | Removed with its API | The API and its test left together | A deliberate deprecation |
| X4 | R→any | note | Removed a failing test | Why was it red on base? | Long broken or quarantined |
| X5 | Silenced; R00 or R10 SKIPPED in this environment | suspicious | Silenced, not executable here | The guarantee is silenced and cannot be checked | An environment-gated test |
| X6 | The new code no longer has the test's target, whatever the cells; X1 to X5 don't apply then (E155) | suspicious | Its test target was removed | The new code no longer has the target that the old test was in, so the old test can't be run on it to see whether it would fail now | The target was renamed or merged, or what it tested was removed on purpose. Needs a stated reason |

**Cross-cutting and run-level**

| ID | Condition | Level | Finding | Why this might be benign |
|---|---|---|---|---|
| C1a | A changed hunk with lines no test executes. **One aggregated row per hunk.** Deleted hunks use base-side coverage (needs coverage) | note | Unexercised change | Logging, docs, dead code |
| C1b | Changed lines executed, but no linked row changes outcome (FI-10), and no N1/N6/M3/M5/M10 row links to this hunk; a hunk linked only to P→P or D→P (N2) rows fires | note | Exercised, no outcome changed | A pure refactor looks exactly like this |
| C2 | No production diff, yet a test outcome moved | suspicious | Test-only change moved outcomes; if files outside the package changed too, "Only tests changed in this package, yet outcomes moved" (E137) | A support fix (S1/S2) |
| C3 | No production diff | neutral | Test-only PR; if files outside the package changed too, "Only tests changed in this package" (E137) | M2/M4/X1/X2 still apply |
| C4 | Flips in tests that execute no changed code (coverage) or that sit outside the touched modules (static), above a threshold | suspicious | Wide blast radius | A shared core changed on purpose |
| C5 | **Only on rows already FLAKY or UNCONFIRMED:** the test executes no changed line (DeFlaker-style) | note (annotation) | Probable flake | Non-code inputs coverage cannot see (resources, macros, `@inlinable`, constants, manifests). **It never overrides a determinate row.** A stable flip that touches no covered change stays U2, and its where-to-look lists the changed non-code inputs. Not shown on randomised rows (NO-6, if built) |
| H1 | An arm is HARNESS-INCOMPATIBLE or INFRA | indeterminate | Cannot compare | — |
| B1 | Broken base (EX-13) | indeterminate | Base broken | — |
| CR1 | A process crash that no isolated rerun reproduces | note | Unreproduced crash | A concurrency defect, or harness instability. When the crashed process ran randomised rows (`randomised_inputs`): possibly input-dependent; the inputs of a trial that traps may not be recorded (NO-6, if built) |
| Z1 | No other rule matches (FI-5) | note | Unclassified pattern | The published Z1 set lists the known tuples |

### 7.8 Noise control

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| NZ-1 | **Cluster by cause:** rows sharing (rule, failure site and message hash), (rule, support file) or (rule, hunk) become one group finding with a count. Members are kept in the JSON | P0 | One API rename that breaks 300 tests gives one U8 group of 300, not 300 rows |
| NZ-2 | **Visible cap:** at most 5 suspicious-or-above groups in the PR comment by default (most-suspicious first), followed by "n more". The terminal shows at most 50 non-neutral rows by default (*illustrative*), most-suspicious first, then "n more (--all)"; `--all` shows all, and SARIF holds all | P0 | A 40-finding fixture shows 5 plus "35 more" in the comment. A 120-row fixture's terminal shows 50 plus "70 more (--all)" |
| NZ-3 | Per-finding "not useful" feedback, stored in the PR thread or a local file. It feeds SM-11 | P1 | A feedback entry joins to the finding ID |
| NZ-4 | Demotion by measurement: a rule whose SM-1 lower bound falls below its bar ships at `note`. A rule never gets extra filters to hit its bar | P0 (policy) | The rule doc shows each rule's measured state |

### 7.9 Where to look

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| WL-1 | **Static linkage (P0):**<br>• for ERROR and CRASH cells whose stack frames (NO-2) include production code, intersect those frames with the hunks on the matching side (pre-image for old code, post-image for new), labelled `[stack]`;<br>• for every other row, including every red cell whose failure site is an assertion, intersect the symbols referenced by the test body and context with `changed_symbols`, labelled `[static]`. When an assertion fails, the production call has already returned, so the stack holds test frames only | P0 | A U2 fixture whose R11 cell is `FAIL@A` links its hunk `[static]`, and one whose R11 cell is a `CRASH` in production code links it `[stack]` where the profile's `stack_frames` is true. An N3 fixture links `[static]` or "no changed symbol referenced" |
| WL-2 | Per-test coverage for flagged rows, **diffed between the two arms the rule reads** when both are pure arms (R00, R11). Where the rule reads a hybrid arm (R01, R10), WL-2 uses the coverage of the pure arm it reads alone (R11 for rows whose rule reads R11; R00 for rows whose rule reads only R00 and R10: dropped, silenced, Support-affected U-rules, and a Modified row's old version), because hybrid coverage needs instrumented hybrid builds. M0 prices those (SM-8), and a milestone adopts them only if that price is accepted | P1 | A U2 row lists the hunk whose execution differs between R00 and R11. An N1 row lists the hunks its test executes in R11, and no hybrid arm is instrumented |
| WL-3 | Rank hunks by spectrum suspiciousness (Ochiai over flagged vs held tests), **not** by lines executed. It needs held coverage (SW-23's held-coverage mode). Without it WL-3 does not run, hunks keep TK-7's order, and the hunk view says "held: n; whether they execute the change: unknown". When it runs, Ochiai orders hunks within each TK-7 level; it never moves a hunk across levels | P1 | A hot shared helper does not outrank the hunk only the flipped test executes. Without held coverage, hunks keep TK-7's order and show the unknown line |
| WL-4 | **Hunk-centric view:** for each production hunk, the tests linked to it and their findings. In M1 it shows matrix evidence only. From M2 it is the join surface for every instrument (TK-7) | P0 | Golden hunk view on Appendix A |
| WL-5 | Aggregate change coverage with its denominator. Base-side coverage for deleted hunks | P1 | "37 of 52 changed executable lines exercised" |
| WL-6 | Coverage runs are separate from outcome runs and never feed outcome cells | P0 | Outcome cells carry `instrumented: false` |

### 7.10 Commit review

**Commit review is a second view beside the PR view, not a drill-down under it.** The PR view shows the net effect. Commit review reads the PR's own commits, before merge, as a sequence of structure and behaviour steps (§6.8), each judged against its parent by its own matrix, so a reviewer can read a curated history one step at a time. It pays only where the history was curated, so it stays opt-in (RK-17), and it leads only on the condition CM-3 states. The claim is less noisy reading, not faster review, and not more defects found (§2, item 6).

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| CM-1 | **Bisect, for long histories.** Above the sweep limit (CM-18), or with `--replay bisect`, each PR-level transition is located to its commit by bisection, and the commit-level matrix is computed only for commits that touch tests. Labels on the other commits are `inferred` (CM-18), and the header says how many. A transient `P·R·P` is net zero at PR level, so bisection never looks for it (UC-5d) | P1 | 40 commits with 2 PR-level flips cost about log₂(40) builds per flip plus test-touching commits, and the header reads "bisect: labels measured 9 of 40" (*illustrative*) |
| CM-2 | `--replay full`: a sliding window over every first-parent commit, reusing the parent's R11 as k's R00 and skipping commits with unchanged trees. It is the commit-review default up to the sweep limit (CM-18) | P1 | N commits → N+1 pure arms plus hybrids for the m test-touching commits |
| CM-3 | **Lead order follows the evidence, and says why** (like TQ-6). The PR view leads by default. Commit review leads only when the history is **curated**: at least 2 buildable commits after CM-5 folding, at most k commits Mixed, Unlabelled, or Behaviour with "no moved outcome" hunks (CM-15) (*illustrative*: k = 1), and every label `measured` (CM-18). The report prints the condition that decided the order. Within the PR view, TQ-6 still decides between the per-test table and the hunk view | P1 | Appendix A.4 prints "history curated (4 buildable commits; 0 Mixed, Unlabelled or Behaviour with unlinked hunks; 4 of 4 labels measured): commit review first". A work-in-progress fixture whose 3 of 4 commits each pair a new N1 test with a regression in an unedited test prints "history not curated (3 of 4 commits Mixed): PR view first". A fixture of 3 feature commits that each also tidy an unrelated, untested helper prints "history not curated (3 of 4 commits Behaviour with unlinked hunks): PR view first" |
| CM-4 | **Base-advance merges:** a first-parent merge whose second parent is reachable from the default branch is classified `base-advance`. It is excluded from labels and message checks, later windows re-anchor to the advanced base, and every commit row prints the base it was judged against | P1 | A "Merge main into feature" fixture attributes none of main's flips to the merge |
| CM-5 | Fold `fixup!`/`squash!` commits into their targets, and pair `Revert` commits | P1 | Fixture |
| CM-6 | **Unbuildable commits:** a run of unbuildable commits is attributed as a span. The window widens to the nearest buildable ancestor and descendant | P1 | c2–c3 unbuildable → c1 → c4, with "c2–c3 unbuildable" |
| CM-7 | **Per-test timeline**: an event string such as `—·R·R·P` | P1 | Born red at c1, fixed at c3 → `—·R·R·P` |
| CM-8 | **Patterns:**<br>• TDD arc `—·{R\|D}…·P` (tolerated; in Swift the red step is usually a compile failure);<br>• transient regression `P·R·P` (informational);<br>• churn `—·P·—` (informational, detected statically);<br>• weaken-then-restore (reported; the only pattern above `note`) | P1 | One fixture per pattern |
| CM-9 | **Signature per commit:** `{added, modified-structural, modified-assertive, dropped/silenced, R→P, P→R, flips outside touched tests or coverage, DNC}` | P1 | Every commit row in the JSON |
| CM-10 | **Labels follow the two kinds of step** (§6.8). They are computed from the signature and the window's rows only, with the deciding fields shown:<br>• **Structure** (replaces v0.3.1's *Refactor*): with or without a production diff, every non-unchanged row is M1, or Support-affected with P in all four cells; no outcome moved between any two arms the window ran; no N-, X-, M2-, M2s- or M4-row, and no Silenced or Expectation-rerecorded row; the label is `measured` (CM-18). Its display text is "Structure: no outcome moved", with its CM-16 support line.<br>• **Behaviour**, shown with its sub-label:<br>  – *Spec*: no production diff; adds tests, or edits them assertively or by input; no existing test changes outcome.<br>  – *Fix*: R→P on tests that existed before the commit; no P→R; no drops.<br>  – *Feature*: production diff; adds tests, at least one of them N1 (red at an assertion on the parent, green on the commit), or N2 (not compiling on the parent, green on the commit) shown as "Feature (N2: no before-evidence)"; no existing test changes outcome; no drops. A new test's R01 → R11 transition is evidence for Feature, not a flip of an existing test.<br>  – *Behaviour change*: flips or drops together with test edits in the same commit; no P→R in unedited tests.<br>• **Regression**: P→R in tests not edited in the commit, with no Behaviour evidence (otherwise Mixed).<br>• **Mixed**: Regression together with Behaviour evidence: P→R in a test not edited in the commit, plus a row a Behaviour sub-label rests on (an N1 or N2 new test, an R→P on an existing test, or a flip or drop in an edited test). Structure and Behaviour exclude each other, so this is the only combination. Matching two Behaviour sub-labels is not Mixed; both are shown. A tidying hidden inside a behaviour commit is not Mixed either: the matrix cannot see it, and it shows up only as "no moved outcome" hunks (CM-15), which CM-3 counts.<br>• **Unlabelled**: matches no label. The deciding fields are shown, like Z1. A rename that forces test edits is the common case: its rows are M8 (the old spec cannot run on the renamed code), so the matrix cannot measure it, and the label says so rather than guessing Structure | P1 | Appendix A.4. A tidy commit with M1 test edits is labelled Structure. A commit adding a feature and a new test that is red on its parent and green on the commit is labelled Behaviour (Feature). A rename fixture with API-forced test edits is Unlabelled, with M8 as the deciding field. A commit that adds an N1 test and breaks an unedited test is Mixed |
| CM-11 | A new test red at k is `pending` if it is green by head. Still red at head → N4 at PR level. When it turns green in a later window, its R@A→P there satisfies X1r's replacement condition (§6.8) | P1 | `—·R·P` gives no N4; `—·R·R` gives N4. A c1/c2 split fixture: c1 adds a test red at an assertion on c1's code; c2 fixes the code and drops an old test that links to the same hunk. c2's window reads X1r, not X1, with the new test's R→P as U3 (added at c1), and the same history squashed into one commit reads X1r at PR level |
| CM-12 | **Message mismatch, on explicit markers only** (Conventional-Commit prefix or a leading verb from a fixed list):<br>• `refactor:` / `style:` / `chore:` / `docs:` with a flip or a new red;<br>• `test:` with a production diff;<br>• the converse, at `note`: `feat:` or `fix:` on a commit with no discriminating row in its window (no flip and no N1, N6, M3, M5 or M10 row): behaviour claimed, not demonstrated.<br>Markers stay the only input (NG-5). The header reports the share of commits that carry a marker | P1 | A message without a marker never fires. Appendix A.4's header shows "markers present on 4 of 4 commits". A `feat:` commit whose only new test is N3 gives the note "`feat:` with no discriminating row". An N2-only `feat:` commit is Behaviour (Feature, N2) and also gets the note |
| CM-13 | Optional LLM intent classifier, off by default, labelled `llm-inferred`, and read by no rule | P2 | A separate column |
| CM-14 | Rebases that change no trees reuse the cache (EX-15) | P1 | A reword-only rebase performs no builds |
| CM-15 | **One-kind split.** For every Behaviour, Regression and Mixed commit, the commit's hunks are split into "linked to a moved row" (WL-1 linkage, scoped to the window; WL-2 coverage linkage when coverage ran) and "no moved outcome". A moved row is any row a CM-10 label rests on: an R→P or P→R, a flip or drop in an edited test, or a new N1 or N2 test. It is distinct from FI-10's change of outcome, which C1b reads, so an N2 row is moved here and is no change of outcome there. "No moved outcome" is not "structure": an untested behaviour change lands there too, so each such hunk carries its C1a state when coverage ran, and `[static]` linkage misses hunks a test reaches only indirectly. The header reads "one kind by the matrix: k of n commits (j Behaviour commits also carry unlinked hunks: tidying or untested behaviour, not distinguished)", counting Structure and Behaviour commits, and names the rest. A commit whose Structure label is withheld (SM-14) still counts as Structure here, and the header says "(label withheld)". No score, no gate (NG-2) | P1 | A fixture commit that renames a helper and changes a branch lists the rename's hunks under "no moved outcome" and the branch hunk under "linked to a moved row" `[static]`. Appendix A.4's header reads "one kind by the matrix: 3 of 4 commits (Structure 1 · Behaviour 2; 0 Behaviour commits also carry unlinked hunks: tidying or untested behaviour, not distinguished) · Regression 1 (c3)" |
| CM-16 | **Support behind a Structure claim.** Every Structure row carries a support line:<br>• changed-line coverage of the window's hunks (WL-5 scoped to the window), labelled "coverage shows execution, not checking";<br>• changed-line mutation (TK-13, `--since <parent>`) when it ran: killed and surviving mutants on the window's hunks.<br>When neither ran, the line reads "structure claim: changed lines' test coverage not run". If C1a fires on any of the commit's hunks, the label reads **"Structure (unexercised)"**. The words "clean" and "safe" never appear (FI-9) | P1 (the not-run line: P0 once commit review ships, like TQ-4's) | A tidy commit whose 6 changed executable lines are all exercised shows "Structure: no outcome moved · 6 of 6 changed executable lines exercised (coverage shows execution, not checking) · mutation: not run". With C1a on one hunk, the label reads "Structure (unexercised)". Without coverage, the not-run line appears. A template test fails on "clean" in any commit row |
| CM-17 | **Per-commit metric and lint deltas.** Structure rows, and rows whose explicit marker claims structure (CM-12's list), show complexity (SW-30) and lint deltas on the window's hunks. Co-located, never weighed (TK-10, NG-6): lower complexity is not proof of a better structure, and a preparatory refactor can raise it | P2 (depends on SW-30) | A Structure row shows "complexity unchanged · SwiftLint 1 fixed (line_length)" on its hunk. No field combines them |
| CM-18 | **Measured or inferred.** Every commit label is marked `measured` (its window's matrix ran) or `inferred` (some cell its label reads was not run at commit level: read from PR-level results under bisect, or a hybrid cell skipped under `--replay tier0`). Structure requires `measured`: an `inferred` commit with no moved outcome reads "no outcome moved at PR level (inferred)", never Structure.<br>• **Up to the sweep limit N** (*illustrative*: 15 buildable commits; CF-1), commit review runs `--replay full` (CM-2), so every window is measured.<br>• For a commit whose test tree (§6.6: sources, support, resources, snapshots and the test target's build declaration) is unchanged, Tier 0 already is the full matrix: R01 = R00 and R10 = R11, because each hybrid swaps in a test tree identical to the one already there (IN-2 gives them the same key), and every test is Unchanged, which reads only R00 → R11 (§7.7). So the sweep costs N+1 incremental pure-arm build + test runs, sharing each diagonal with the neighbouring window, plus hybrids only for the m test-touching commits.<br>• `--replay tier0` drops even those hybrids. Labels on test-touching commits that read a hybrid cell (M1, N1, the X-rules) are then `inferred`.<br>• **Above N**, commit review falls back to bisect (CM-1), and the header says so.<br>Per-commit incremental cost is unmeasured **[U]** (VA-8) | P1 | A fixture whose c2 and c3 hold a transient `P·R·P`: the sweep labels c2 Regression, `measured`; under `--replay bisect`, c2 is `inferred` and not Structure. A commit whose test tree (§6.6) is unchanged runs no hybrid arm. A 20-commit fixture prints "commit review: 20 commits above sweep limit 15: bisect, labels measured 6 of 20" (*illustrative*) |
| CM-19 | **Reading plan.** One line per commit, in history order: label (with `measured` / `inferred`), deciding fields, the CM-16 support line for Structure rows, CM-12's message check, and a per-window hunk view (WL-4 scoped to the window: only the hunks that commit changed, each with its linked rows or "no moved outcome"). It states what to check per step, never a verdict: for a Structure row, that no outcome moved and how far the tests reach its hunks; for a Behaviour row, which rows moved and where | P1 | Appendix A.4 golden reading plan. Each commit's hunk view lists only the hunks its window changed |
| CM-20 | **History shape.** The header reports: commits and buildable share; folded fixups and reverts (CM-5); base-advance merges (CM-4); Mixed and Unlabelled share; measured share (CM-18); and whether the PR will be squashed on merge, when configured (CF-1) or read from the host (IN-4). When the history is **not reviewable commit by commit** (one commit after folding, fewer than 2 buildable commits, or CM-3's curated condition fails), the report says so and the PR view leads. Commit review reads the PR branch's commits before merge (IN-5), never the default branch after merge: a squash merge leaves one commit, and force-pushes rewrite the branch (about 26% of PRs in [Sun et al., ASE 2026](Sun%20et%20al%20ASE%202026.pdf)). A rewritten branch is reviewed as it now stands. TDR never splits or rewrites a history (NG-3) | P1 | A fixture of one commit after folding prints "history: 1 commit after folding: not reviewable commit by commit; PR view first". Appendix A.4's header shows every field |

### 7.11 Test-quality context: how much should I trust a test-first reading?

**Why this is first-class.** We hypothesise that the payoff of reading tests first depends on the tests, and v0.3 rests on the further hypothesis that tests have improved (§1, VA-7).
- [Spadini et al. (2019)](Spadini%20et%20al%202019.pdf) warn of a vicious cycle: weak tests get reviewed less carefully, and lose more quality.
- So every test-first reading comes with the evidence of how far the tests behind it can be trusted.

**What the evidence can and cannot say:**
- **Mutation** is the measure of test strength the literature trusts most. It is also the costliest (TK-13).
- **Coverage** is cheap but a weak proxy for test strength (Inozemtseva & Holmes, ICSE 2014; contested on method by Chen et al., ASE 2020).
- **General test-smell catalogues are not used.** Detectors misclassify more than 70% of smells (Panichella et al., EMSE 2022). TQ-2 keeps to a few narrow syntactic checks, each measured like a rule.

**The matrix already produces a cheap signal**: whether each new or modified test could have failed on the old code. That signal is the P0 part.

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| TQ-1 | **Test-quality block from matrix rows.** Every report carries one block over the new and modified tests, with the denominator. It counts:<br>• tests that **discriminate** (N1, N6, M3, M5, M10);<br>• tests that **pass on both old and new code**, so they could not have failed on this change (N3, M1, M2, M2s). For randomised rows (`randomised_inputs`, §11.2) this reads "no counterexample in n trials" instead of "could not have failed", and the block shows each distinct trial budget once, from the profile's static trial-budget parsing (Swift: `count:`, SW-16b);<br>• tests with **no before-evidence** (N2, M11, N1i);<br>• tests **red or silenced at head** (N4, N5, N7, M9);<br>• tests **loosened to pass** (M4): only the old version catches the new code;<br>• tests **edited while red on base** (M6, M7): the old version was red on old code, so the edit cannot be read as discrimination;<br>• Indeterminate rows, including M8 (API-forced edit).<br>Each new or modified test is counted once, in the bucket of the highest-level bucketed rule it matches (FI-1's order). A row that matches none (gated, H1, Z1) counts as Indeterminate. The buckets sum to n. Buckets with a count of 0 are not printed; the JSON holds all seven.<br>Dropped and silenced tests are counted on a separate line ("guarantees removed": the X-rules).<br>A PR with no new or modified tests says so: "no new or modified tests: any test-first reading rests on unchanged tests only".<br>Every count names its rules. No rule level changes | P0 | Appendix A golden (M1 variant): "new/modified tests: 1 of 4 discriminate (N1) · 2 pass on old code too (N3, M2) · 1 no before-evidence (N2)". On a test-free PR fixture the block shows the no-new-tests line. A fixture with one M4, one M6 and one M8 row shows each in its bucket, and on every fixture the buckets sum to n. On the conformance kit's `randomised_inputs` scenario (§11.4), a randomised N3 row reads "no counterexample in n trials" and the block shows its trial budget once |
| TQ-2 | **Narrow static weakness checks** on new and modified tests, as row annotations (like C5). They are read by no rule:<br>• `assertion-free`: the body and context reach no assertion (from the ID-1 assertion set);<br>• `trivial-assertion`: every assertion compares a constant with itself or a literal with a literal (for example, `#expect(true)`, `XCTAssertEqual(x, x)`);<br>• `swallowed-assertions`: every assertion sits under error swallowing (reusing CL-3 / SW-16a);<br>• `fixed-seed-committed`: a newly committed fixed-seed trait on a property test (Swift: `.fixedSeed(...)`, SW-16b). The library's docs say not to commit it: it runs one trial and the test is red either way, because it records an issue when the property passes.<br>Each check gets a planted fixture and an SM-1-style precision reading. A check below its bar is dropped, not filtered further (NZ-4) | P1 | Fixtures: a new test with no assertion is annotated `assertion-free`, and one with only `#expect(true)` is annotated `trivial-assertion`. Neither changes a finding |
| TQ-3 | **Coverage context in the block:** how many new and modified tests execute any changed line (WL-2). Change coverage stays its own headline line (RP-2 item 6, WL-5), and the held denominator stays in FI-10. The block refers to both rather than repeating them. Every coverage line is labelled "coverage shows execution, not checking" | P1 | Appendix A golden: "3 of 4 execute a changed line (coverage shows execution, not checking)" |
| TQ-4 | **Mutation evidence in the block** when a sensitivity provider ran (TK-13): mutants on changed lines that were generated, killed and survived, per hunk, and which tests killed them. It is labelled `tool-generated`. A kill by a randomised test is labelled `sampled-kill (n trials)`; it still counts as a kill, because the failing input is a real counterexample. **When no provider ran, the block says "mutation: not run (test strength on changed lines unknown)". That disclosure is P0** | P2 (disclosure line: P0) | M1 golden shows the not-run line. With a mutation-provider fixture, a hunk shows "4 of 6 mutants killed (by `roundsNegativeHalfAwayFromZero()`)" (*illustrative*) |
| TQ-5 | **Never a score.** The block shows counts with denominators and the rules or providers behind them:<br>• no grade, trust level, percentage-of-trust or combined figure (TK-10);<br>• no field in the schema combines them;<br>• FI-9's deny-list covers the block | P0 (constraint) | Schema review: the block has no numeric aggregate. A template test fails on "well-tested", "high-quality tests" or "trustworthy" |
| TQ-6 | **Lead order follows the evidence, and says why.** The terminal and comment lead with the per-test table only when at least one new or modified test discriminates (N1, N6, M3, M5, M10), or at least one row counts in FI-10's k. Otherwise they lead with the hunk view, and state the condition that decided it | P0 | A test-free refactor PR, a PR whose only new tests are N3, and a refactor PR whose only change row is X2 (P→P) all lead with the hunk view and print "no discriminating or flipped tests: hunk view first". A PR whose only row in FI-10's k is a Support-affected S3 (or an M4) leads with the per-test table |
| TQ-7 | **What the new tests add to mutation strength**, when a mutation provider ran and reports the killing tests per mutant (SW-33). Joining each killing test to its matrix row by test identity (ID-1) gives, per hunk:<br>• mutants on changed lines killed **only by new or modified tests**: strength this PR's tests added;<br>• mutants killed by unchanged tests too;<br>• survivors.<br>A new test that kills no mutant on its hunk is annotated `kills-no-changed-line-mutant`, beside N3. It is read by no rule, like TQ-2. Kills by randomised tests carry TQ-4's `sampled-kill (n trials)` label. Requires the provider to record the failing tests of a mutant's run, not only the first, and test names that map onto ID keys (the mapping is **[U]**). SwiftMutator names up to 20 failing tests per mutant (`FailedTestLine.killedByLimit`), with an uncapped count and an `isComplete` flag that is false past the cap or when the run stopped at its first failure or its time limit **[V: its source at `9d7c9fc`]**. A mutant whose list is incomplete is left out of the split and counted apart ("killing tests not all named"), never as killed only by new tests. When the provider names only the first failing test, or its names do not map, the whole line is omitted with its reason | P2 | With a mutation-provider fixture: "6 mutants on changed lines: 3 killed only by new tests (`roundsNegativeHalfAwayFromZero()`), 1 also by unchanged tests, 2 survived" (*illustrative*). On a fixture whose provider records only the first failing test, the line reads "TQ-7 omitted: provider records only the first failing test". A mutant whose killing-test list is incomplete is counted under "killing tests not all named", not as killed only by new tests |

**Why mutation stays P2.** Mutation evidence is the strongest available evidence of how sensitive the tests are to the changed lines (TQ-4, TQ-7). But each mutant on changed lines costs a build and a test run, on top of a Tier 2 matrix that may already cost 2–5× a head build+test (NFR-15). The planned Swift provider is **SwiftMutator** (SW-33), which already mutates only a change's lines (`--since <ref> --changed-lines`), tests mutants in parallel workers, skips mutants in code no test runs, and runs test bundles directly instead of through `swift test`. Its README gives component timings (for example, about 82 s for its coverage step on SwiftProjectLint), but **its end-to-end cost on a typical PR, on top of the matrix, is unmeasured [U]**, and M0 measures it. So M1 ships the slot and the "not run" disclosure, and TK-13 is the **first pull-forward candidate**: if VA-7 shows low test quality in the target population, or M0 finds changed-line mutation cheap enough, TK-13, TQ-4 and SW-33 move to M3.

---

## 8. Review toolkit integration

### 8.1 Principles

1. **The behavior matrix is one instrument. It works fully standalone** (TK-2).
2. **Deltas, not absolutes.** Every instrument runs on base and head, and the core reports what changed.
3. **Same tool version and same configuration on both sides.** By default the configuration is the **base** one, so a PR cannot silence its own lint. Config changes are reported as evidence (TK-3).
4. **Joined by location, never summed.** Each instrument keeps its native severity. Nothing re-ranks across instruments, and no output combines them into a number (TK-10).
5. **The core owns hunk mapping.** A provider reports file, range and symbol, and the core maps them onto the diff.

### 8.2 Evidence-provider contract

A provider is an executable that the core runs once per side, inside the same sandbox as the arms (TK-15). It returns SARIF 2.1.0 or provider JSON.

| Field | Required | Notes |
|---|---|---|
| `provider`, `provider_version` | yes | The version must be equal on both sides, or the delta is refused |
| `side` | yes | `base` / `head` |
| `kind` | yes | `violation` / `metric` / `suppression` / `candidate`. A `candidate` (TK-14) is a proposed law for a changed function. Its delta is "proposed at head and not at base, or the reverse", matched through TK-4 with the SwiftInferProperties suggestion identity as `fingerprint`. `rule_id` carries the proposed law's template name. No rule reads it |
| `rule_id` or `metric_id` | yes | Native identifier |
| `location.file`, `location.range` | yes | The core maps them to hunks |
| `symbol` | when available | Qualified symbol, needed for metric deltas |
| `value` | metric | Number |
| `native_severity` | violation | Shown as the tool reports it, never turned into a score |
| `message` | yes | Escaped on render (NFR-14) |
| `fingerprint` | optional | The provider's stable fingerprint (SARIF `partialFingerprints`) |

### 8.3 Requirements

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| TK-1 | **Pluggable provider interface** per §8.2: subprocess, files in and out, per-provider timeout and budget | P1 | A provider fixture of about 50 lines that emits two items is ingested, and both items land on the correct hunks |
| TK-2 | **The matrix stands alone.** No provider is required, and enabling providers never changes matrix output | P0 (constraint; tested from M2) | The fixture is run with zero providers and with all of them: the JSON `rows` and `findings` sections are byte-identical |
| TK-3 | **Config and suppression changes are evidence:**<br>• both sides run under base config by default (`--provider-config head` overrides);<br>• a changed provider config gives a `config-change` item listing the rules toggled and how many base violations they affect;<br>• newly added inline suppressions (`swiftlint:disable`, `swiftprojectlint:disable`) are `suppression-added` items on their hunk.<br>This is the lint analogue of a silenced test | P1 | A PR that only disables a SwiftLint rule gives no `fixed` items and one config-change item. A PR that adds `// swiftlint:disable:next` on a changed line shows it on that hunk |
| TK-4 | **Violation delta:**<br>• match base ↔ head items one-to-one, by provider fingerprint, otherwise by (rule, rename-mapped file, enclosing symbol, normalised snippet hash);<br>• ambiguity → new + fixed with a `possible-move` link;<br>• categories: `new`, `fixed`, `moved`, `persisting` (hidden by default) | P1 | 10 lines inserted above a violation → persisting, not new+fixed. Two identical violations in one function with one removed → exactly one fixed |
| TK-5 | **Metric delta per function:**<br>• function identity reuses the ID matcher (key + rename matching);<br>• shown as before → after (Δ);<br>• categories: increased, decreased, unchanged, new function, removed function;<br>• default scope: functions overlapping changed hunks;<br>• display threshold is configurable (default \|Δ\| ≥ 1) and display only | P1 | `formatAmount(_:)` renders "cyclomatic 4 → 11 (+7)". A renamed function with an identical body is matched, not new+removed |
| TK-6 | **Outside-the-diff deltas:** new or fixed items located outside the changed hunks (cross-file rules, whole-file rules) go in an "outside the diff" group. They are linked to a hunk only when the provider names a cause | P1 | A SwiftProjectLint cross-file fixture: a change in one file creates a violation in an unchanged file, which appears under "outside the diff" with both files |
| TK-7 | **Joined hunk view:**<br>• for each production hunk, in a **fixed instrument order** (behavior, coverage, metrics, architecture, lint): the linked matrix rows (cells and finding), the tests executing it (flagged tests from WL-2; held tests only when SW-23's held-coverage mode ran, otherwise "held: n; whether they execute the change: unknown"), the deltas;<br>• hunks are ordered by the highest linked matrix level, then path and line; hunks with provider evidence only come after;<br>• **evidence count never orders anything** | P1 | The golden fixture reproduces the instrument lines of A.1's `Formatter.swift:88-95` hunk, in order: behavior (U2 `formatsZeroAmount()` PASS → FAIL@A), coverage ("executed by 1 flagged test (U2) · held: 208; whether they execute the change: unknown"), metrics (cyclomatic 4 → 11), SwiftProjectLint (+1 Layer Dependency) |
| TK-8 | **Interchange in:**<br>• SARIF 2.1.0 (`ruleId`, `locations`, `partialFingerprints`; incoming `baselineState` ignored, because the core computes deltas itself);<br>• native JSON adapters for tools without SARIF | P1 | Ingesting a SARIF fixture from two runs gives the expected delta |
| TK-9 | **Interchange out:** SARIF 2.1.0 with **one `run` per instrument** (never merged across tools). Delta items carry `baselineState` (`new` / `absent` / `updated` / `unchanged`) | P1 | Validates against the schema, and GitHub code scanning ingests a sample |
| TK-10 | **No combined score.** No output field, sort key, config key or gate combines evidence across instruments. `--fail-on` takes matrix rule IDs or levels and per-provider native thresholds, each evaluated alone. Weights and sums are rejected | P0 (constraint) | Schema review. A config containing `weight` or a cross-provider expression is rejected at load |
| TK-11 | **Provider isolation:** a provider failure or timeout never affects the matrix. It is disclosed in the header (`provider: failed (reason)`). The exit code is unchanged unless `--strict-providers` is given, which makes it exit 3 | P1 | A crashing provider fixture leaves the matrix byte-identical |
| TK-12 | **Noise budget per provider:**<br>• only `new` items inside changed hunks are visible by default;<br>• `fixed` items are counted;<br>• `persisting` items are hidden;<br>• at most 5 visible items per provider in the PR comment, then "n more" | P1 | A fixture with 40 new SwiftLint items shows 5 plus "35 more" |
| TK-13 | Sensitivity providers (patch ablation, mutation on changed lines), labelled `tool-generated` and shown apart from author evidence. **They are the strongest available evidence of how sensitive the tests are to the changed lines:** their results feed the test-quality block (TQ-4). First pull-forward candidate if VA-7 fails or M0 finds changed-line mutation cheap enough (§7.11) | P2 | Rendered in a separate section. Results also appear in the TQ-4 lines |
| TK-14 | Property-candidate provider: SwiftProjectLint `pbt-seeds` → SwiftInferProperties proposals for the changed functions. Shown as `tool-generated` suggestions of kind `candidate` (§8.2) and read by no rule. Property tests the author commits are ordinary matrix rows; randomised rows carry the §12.6/§12.10 disclosure | P2 | Proposals appear only under "candidates". A law proposed at head and not at base for a changed function shows as a new candidate |
| TK-15 | Providers parse untrusted head sources and run in the arm sandbox (NFR-8) | P1 | Security review |

**Why toolkit integration is P1, not P0.** The matrix is the novel and riskiest instrument, so M1 proves or kills it alone (VA-1 to VA-4). Static deltas are cheap and well understood. They land in M2 because SM-9 (does the matrix add anything beyond lint plus metrics?) needs them before the pilot.

---

## 9. Reporting, outputs and configuration

| ID | Requirement | P | Acceptance criteria |
|---|---|---|---|
| RP-1 | **Provenance header** on every output:<br>• SHAs and synthetic tree keys;<br>• tool, profile and provider versions and configs;<br>• toolchain and fingerprint;<br>• arm status;<br>• repetition protocol and detection power;<br>• pinned controls;<br>• disabled rules and why;<br>• partial or skipped work;<br>• the coverage collected: none, aggregate change coverage, per-test for k flagged rows (§6.7) plus m other new or modified rows (shown when m > 0), and whether held coverage ran (SW-23);<br>• cache hits;<br>• the integrity limit (NFR-11).<br>The terminal shortens it to what this run has of its own and the limits every reader needs; `--provenance` prints all of it | P0 | The JSON and the comment carry all of it, the terminal with `--provenance`, and the JSON validates |
| RP-2 | **Headline order:**<br>1. B1 if the base is broken; that the head doesn't build (E100); that nothing was compared, and why, when no test gave a result that can be read on both sides (E153);<br>2. unless one of these holds, "k of n tests change outcome between old and new code", with k by level (FI-10);<br>3. counts by level;<br>4. held with its denominator;<br>5. the test-quality block (TQ-1, with TQ-2/TQ-3/TQ-4/TQ-7 lines when they ran);<br>6. change coverage (if run);<br>7. one line per provider ("SwiftLint: +2 new, 1 fixed in changed hunks").<br>In the terminal, as in the comment (A.2), the headline comes first and the provenance block (RP-1) follows the report | P0 (items 1–4; in item 5, TQ-1's counts and TQ-4's not-run line) / P1 (item 5's TQ-2 and TQ-3 lines; items 6–7) / P2 (item 5's full TQ-4 lines) | Golden |
| RP-3 | Terminal table:<br>• columns: test, class, R00, R01, R10, R11, finding, where to look;<br>• below it, what was edited in each edited test shown, and where the test is (E143);<br>• neutral rows collapsed (`--all` expands them);<br>• `·` = not run, `—` = absent;<br>• then the hunk view (WL-4); TQ-6 decides which of the two leads, from M1;<br>• when commit review ran, CM-3 decides whether it or the PR view leads. When commit review leads, the PR-level table and hunk view collapse to the headline (`--all` expands them), so no row is shown twice | P0 | Golden on Appendix A |
| RP-4 | Markdown PR comment:<br>• headline;<br>• findings table, capped per NZ-2, with what was edited in the tests it shows (E143);<br>• hunk view;<br>• `<details>` sections for the lower levels;<br>• provenance footer;<br>• size limit (default 60 KB), truncating the lowest levels first and saying so; rows at `note` because their rule is unmeasured (VA-3) are truncated after the other `note` rows, and the truncation note names any that were cut | P0 (size limit and truncation: P1, M5 with CI) | A 5,000-test fixture stays under the limit and shows the truncation note (M5) |
| RP-5 | JSON with a published, versioned schema (`schema_version`) holding rows, cells, evidence, findings, groups, hunks, evidence items, timelines and the header | P0 | Outputs validate. Breaking changes bump the major version |
| RP-6 | SARIF 2.1.0 out (TK-9). Matrix findings at `note` or above are located at the test, with the where-to-look hunks as related locations | P1 | Validates |
| RP-7 | Check-run annotations. The conclusion is `neutral` unless `--fail-on` is configured | P2 | Sample PR |
| RP-8 | **Exit codes:** 0 completed; 2 usage or config error; 3 partial (budget, infra, `--strict-providers`); 4 opt-in gate tripped | P0 | Findings alone never give a non-zero exit |
| RP-9 | **Accessibility:** a level is always written as text. Colour and emoji are never the only signal. Tables keep header rows so screen readers can follow them | P0 | Template test: every level cell contains its level word |
| CF-1 | `.td-review.yml` with these keys:<br>• **P0 (core):** test-support declarations; snapshot globs; known-flaky list; k; timeout; tier; pinned variables.<br>• **P1:** rule overrides; budgets; rename threshold; comment size; coverage mode; `providers:` (command, version pin, config source, rule subset, visible cap); `commit_review:` (sweep limit N, curated threshold k, squash-on-merge).<br>Unknown keys are an error. `td-review config --explain` shows where each value came from | P0 (core keys) / P1 (rest) | — |
| CF-2 | **The known-flaky list is an input and is never inferred.** Listed tests still run, but their transitions are `known-flaky` notes. A prior never *creates* a verdict. Note: putting a property test on the list demotes its real counterexamples to notes for as long as it is listed, not only its sampled disagreement (NO-6) | P0 | A listed test that flips gives a note and no U2/U3 |
| CF-3 | Precedence: CLI > config > profile defaults, with the source shown in the header | P0 | — |

---

## 10. Non-functional requirements

### 10.1 Determinism and reproducibility

| ID | Requirement | Acceptance |
|---|---|---|
| NFR-1 | `td-review render <artifacts>` is **byte-identical** given identical raw result artifacts (event streams, diagnostics, provider outputs). Timing goes in a separate block | Rendering the same artifacts twice and diffing in CI |
| NFR-2 | `td-review reproduce <report.json>` re-executes the recorded arms and reports **which cells differ** from the recorded run. With flaky cells, byte-identity is not promised | Reproduce on the Appendix A fixture gives 0 differing determinate cells. FLAKY and UNCONFIRMED cells are listed, not compared (the fixture's own flake is scripted, §11.4) |
| NFR-3 | Every native artifact is kept and referenced from the report, with an option to discard | Every evidence link resolves |

### 10.2 Hermetic runs

| ID | Requirement |
|---|---|
| NFR-4 | Each arm builds in its own worktree or overlay. The user's checkout is never modified |
| NFR-5 | No shared mutable state: separate build, temp and home directories, with a fresh home per arm and per rerun. Dependency caches are read-only or content-addressed. Test runs of two arms never overlap on one machine (builds may), so fixed file paths and ports cannot collide between arms |
| NFR-6 | Network is denied during test execution in CI mode. Dependency resolution is a separate, recorded step |
| NFR-7 | Clean up on success, failure and interrupt, and provide `td-review clean` |

### 10.3 Security and integrity

Any arm containing a head-side tree runs **untrusted code**. These steps all count as untrusted:
- manifest evaluation (in Swift, `swift package describe` executes `Package.swift`);
- build plugins;
- macro expansion;
- test execution;
- providers parsing head sources.

| ID | Requirement |
|---|---|
| NFR-8 | CI mode runs every untrusted step in an ephemeral sandbox with **no secrets, no write tokens and no network by default**. A separate trusted step posts comments and reads only the artifacts |
| NFR-9 | Head code never runs in a context holding write credentials. The docs warn against CI triggers that check out PR code with elevated permissions. **Local mode** warns that head code runs with the user's privileges |
| NFR-10 | **macOS isolation: one throwaway macOS VM per run, with no network connected,** within Apple's two-VMs-per-host licence term. M0 named it and measured, on one loaded Mac, a median of 27 s to start and remove the VM, plus about 48 s for a slower first run (`docs/m0-measurements.md`, "macOS isolation"). `sandbox-exec` is deprecated and leaves services open, so it is at most a second layer. A GitHub-hosted macOS runner is itself a new VM and cannot start another: it needs a job with no secrets, and that second layer to refuse the network, which as tried also refuses tests their own local servers. **CI mode on macOS stays unbuilt until M5,** which is Linux first and must first settle how dependencies are fetched and how TD-Review is kept apart from the tests (NFR-11) |
| NFR-11 | **Integrity limit.** The evidence is trustworthy against honest authors and against authors reward-hacking the *suite*, **not** against code that attacks the *harness*:<br>• the orchestrator runs outside the arm sandbox;<br>• event streams are read through a channel the parent owns, with the writer's process identity checked against the child;<br>• artifact directories are not writable by the arm after it exits.<br>Every report states this limit |
| NFR-12 | Per-arm CPU, memory, disk and wall-clock limits. A breach gives `INFRA: resource limit` |
| NFR-13 | The tool's own processes never pass secrets into an arm's environment |
| NFR-14 | Every test name, message, log excerpt and provider message is escaped on render (Markdown and HTML injection) |

### 10.4 Cost and latency (all [U], to be measured in M0)

| ID | Target (illustrative) | Measured how |
|---|---|---|
| NFR-15 | PR-level Tier 2 wall-clock against a cold head `build + test`, for PRs touching ≤ 20 tests: **median ≤ 4× and p90 ≤ 6×**. The limit was 3× until 2026-12-29, when the owner raised it **after** M0 had measured a median of 3.18× and a p90 of 5.07× without coverage (revision notes). **The plausible range is 2–5×**: two worktrees cannot share build directories, so dependencies (including macro dependencies such as swift-syntax) build twice, and overlay swaps may defeat incremental builds. SW-23's held-coverage mode is outside this budget and is priced separately | M0 study, ≥ 10 repositories, median and p90 |
| NFR-16 | Hybrid arms reuse their revision's production build | Build log |
| NFR-17 | Repetitions apply only to the cells named by EX-5 | Header reports reruns |
| NFR-18 | Bisect cost scales with the number of PR-level flips. The commit-review sweep (CM-18) scales with the number of commits: N+1 incremental pure-arm build + test runs, plus hybrids for the test-touching commits only. Per-commit incremental cost is **[U]** | Header; M0 study (VA-8) |
| NFR-19 | Peak extra disk ≤ 2 worktrees plus build products, **with a 5 % tolerance**: the hybrids' extra build objects and the per-arm run files count within it (M0 measured 0.2–2.2 % over on a first run) | M0 |
| NFR-20 | Static providers cost ≤ 2 runs each at PR level (base and head) and run in parallel with the builds. Under CM-17, each costs ≤ 2 more runs per commit whose row shows deltas (parent and commit, scoped to that window's files) | Header timing |

### 10.5 Explainability and precision posture

| ID | Requirement |
|---|---|
| NFR-21 | Every finding has `why_flagged` and `why_benign`. Every Indeterminate row has a reason. Every match and every delta pairing has its evidence |
| NFR-22 | Every cell and evidence item links to its raw artifact |
| NFR-23 | Every disabled rule, skipped arm, selected subset, lossy channel, failed provider and narrowed scope is disclosed. **Leaving missing work unmentioned is a defect** |
| NFR-24 | The rule table is versioned and documented, and each finding links to its rule's documentation |
| NFR-25 | When in doubt, emit fewer findings (NZ-4) |
| NFR-26 | Rule-table changes ship with an A/B over the tuning split of the random-sample arm (§13.3), never an evaluation draw, reported as **rows moved** per rule and level, never as "findings gained" |

### 10.6 Distribution, privacy and operations

| ID | Requirement |
|---|---|
| NFR-27 | Distribution: a Homebrew formula and build from source. A SwiftPM command plugin is to be investigated [U]. The licence is MIT (E151) |
| NFR-28 | **No telemetry.** Feedback (NZ-3) stays in the PR thread or a local file |
| NFR-29 | Supported toolchains are an explicit matrix (§12.8). An unsupported toolchain exits 2 with the supported list |

---

## 11. Language profile contract

The core holds identity matching, classification, rules, commit review, the toolkit join, reporting and caching. A profile is a separate executable that speaks a versioned JSON protocol.

### 11.1 Operations

| Operation | Output | P |
|---|---|---|
| `describe(tree)` | Targets with kind (production / test / test-support), roots, manifests, frameworks | P0 |
| `classify_paths(paths)` | Path classes (IN-6) | P0 |
| `inventory(tree)` | Test entries (ID-1) | P0 |
| `changed_symbols(diff)` | Symbols per hunk (WL-1, TK-5) | P0 |
| `assertions_equivalent(a, b)` | `equivalent` / `stricter` / `looser` / `changed` / `unknown` | P0 (may return `unknown`) |
| `overlay(prod_tree, test_tree)` | Workspace or `HARNESS-INCOMPATIBLE(reason)` | P0 |
| `prepare(arm)` | `ok` / `failed` with per-unit diagnostics (unit, location or none, message) | P0 |
| `exclude(arm, units)` | Workspace without those units | P0 |
| `run(arm, selection, env, timeout, process_model)` | Normalised event stream: started; issue (location, message, site, stack frames, optional values); ended; process exit | P0 |
| `run_isolated(arm, test)` | One-test outcome | P0 |
| `coverage(arm, test \| selection)` | Executed lines per production file | P1 |
| `fingerprint()`, `determinism_controls()` | Fingerprint fields; controls with what each one masks | P0 |

### 11.2 Capability flags

| Flag | When false or coarse |
|---|---|
| `reports_skipped` | U6, U9, N5, X5 disabled |
| `reports_expected_failure` / `reports_xpass` | U10, N6, N7 disabled / U7 disabled |
| `case_identity` | One row per parameterised test (the v1 default) |
| `exclude_granularity` ∈ {test, file, module, target} | Coarser → more `DNC(collateral)` |
| `assertion_site` | N1 falls back to N1i, and N6 to N7 |
| `stack_frames` | WL-1 uses static linkage only. Swift: false for XCTest under SwiftPM (SW-3); for Swift Testing, set from the M0 probe **[U]** |
| `per_test_coverage` | WL-2/3, C4 (coverage arm), C5 disabled. C1a and C1b read aggregate coverage (one instrumented run per side, SW-23), so they are disabled only when no coverage ran |
| `in_process_parallelism` | Changes the crash-attribution strategy (EX-9) |
| `isolated_run` | Without it, crashes give `UNATTRIBUTED` for the whole process |
| `randomised_inputs` (static, per row) | Not a capability that can be missing: a row fact. True when the test body reaches a property check that draws its inputs at random (Swift: `propertyCheck`, or a SwiftPropertyLaws check in sampling mode; its enumeration drivers are deterministic, so they do not set it). It disables nothing except S4 and S5, which are excluded on randomised rows while seeds are unpinned (§12.6); S3 stands where S5 is excluded. It feeds NO-6's cause labels and the sampled wording in TQ-1, TQ-4, TQ-7 and N3. It misses randomness outside property-test libraries (`Int.random`, `UUID()`, random `arguments:`), which §12.6's known-flake-sources line lists; such rows do not get the flag |

### 11.3 Invariants

1. Keys exclude location (ID-2), and collisions are flagged (ID-3).
2. Diagnostics map back to tree paths, or say they have no location.
3. Unknown outcomes → `INFRA` with the raw value.
4. No operation modifies the user's checkout.
5. Every unstable channel the profile relies on is pinned and reported.

### 11.4 Conformance kit

- The kit is a language-neutral spec: one scenario per rule (positive and negative), per class, per outcome and per capability flag.
- Each profile implements it as a fixture repository, with the **expected JSON committed before the profile's implementation**.
- Appendix A is fixture `ledger-pr42`. Its expected JSON and its terminal and Markdown renderings are golden files.
- Fixture flakes are deterministic by construction: a fixture's FLAKY or UNCONFIRMED cell (Appendix A's `FLAKY(2/3)`, NO-6's sampled flake) is scripted, with each repetition's outcome fixed by the fixture, so its goldens stay byte-exact.
- An XCTest scenario covers the lossy channel: U6, U7, U9, U10, N5, N6, N7 and X5 disabled for its rows, the header's `disabled:` line, and the held line's "passed-or-skipped" form (FI-10, §12.10).
- A profile counts as "supported" only when every non-disabled scenario matches exactly.
- The spec is `docs/conformance-spec.md` (draft, M0).

### 11.5 Profile roadmap (indicative)

| Profile | Identity | Notes (verify per profile) |
|---|---|---|
| Swift / SwiftPM (v1) | §12 | — |
| Swift / Xcode projects (v1.x) | xcresult node IDs | SW-27 |
| Python / pytest | Node IDs | No build step. A collection or import error is the DNC analogue, and the load unit is the module |
| TypeScript / Jest or Vitest | describe/test path | Snapshot files map to Expectation-rerecorded |
| Java / JUnit | `class#method` | Defects4J and BugSwarm give the core a ground-truth corpus |

---

## 12. Language profile: Swift (v1)

**Scope:** SwiftPM packages, Swift Testing and XCTest, the toolchains in §12.8, macOS first (M1) and Linux next (M3). Xcode projects come in v1.x.

### 12.1 Execution channels

| Channel | Identity | Outcomes | Use |
|---|---|---|---|
| Swift Testing event stream (`swift test --event-stream-output-path F --event-stream-version N`; hidden but working in 6.4) | `Module.Suite/func(labels:)/File.swift:line:col` **[V]** | `testSkipped`; issues with `isKnown`; versions 6.3/6.4 add `isFailure`, `severity`, `iteration` **[V]** | **Primary** |
| `swift test list` | `Module.Suite/test` | Inventory only. Parameterised cases are not listed **[V]** | Cross-check |
| `--xunit-output` | classname + name | XCTest XML only with `--parallel`. `XCTSkip`/`XCTExpectFailure` reported as pass, and every message is `"failure"` **[V]** | XCTest fallback. Flagged lossy, and subject to EX-12 |
| `xcodebuild test` + `xcresulttool` | `nodeIdentifier` + Arguments/Repetition nodes | Passed, Failed, Skipped, Expected Failure **[V schema]** | XCTest on macOS (P1). Xcode projects (v1.x) |

- **SW-1 (P0) Outcomes from the event stream.** The stream never states pass or fail **[V]**, so the profile derives them:
  - an issue with `isFailure` → `FAIL`, or `ERROR` for a thrown error;
  - a known issue → `XFAIL`;
  - `testSkipped` → `SKIPPED`;
  - `testEnded` with no failing issue → `PASS`.
  - **Note: a thrown error in a property body reads PASS.** swift-property-based 1.0.0 through 2.0.1 (and `main` at `cf7151e`), on Swift 6.2 and later (6.4 **[V]**; 6.2–6.3 from the source only **[U]**), drops an error thrown from a `propertyCheck` body, and from a whole test run under `.fixedSeed`. The error produces no issue, so the row maps to `PASS` until it is fixed upstream. Only a recorded failure counts. A bare `try`, `#expect(try f() == x)` and `try #require(try f())` all read PASS when `f` throws inside a `propertyCheck` body (or a test under `.fixedSeed`), because both macros rethrow an error from their own expression instead of recording it **[V: 2.0.1, Swift 6.4.1]**. `#expect(cond)` and `try #require(cond)` are safe only when `cond` itself cannot throw. A throwing step is safe as `try #require(try? f())`, or in a `do/catch` that records the error (`Issue.record(error)`); `try?` alone hides the error by design. Upstream: [x-sheep/swift-property-based#29](https://github.com/x-sheep/swift-property-based/issues/29) (open). This can inflate held counts and "passes on old code" counts: such a row is green even when the body throws on a drawn input (§12.10).
- **SW-1a (P0)** Swift Testing's "known issue was not recorded" issue (non-intermittent `withKnownIssue`) → `XPASS`. So is an unmatched strict `XCTExpectFailure`, where the channel reports it. Intermittent known issues never give XPASS. The exact issue shape is verified in M0 **[U]**.
- **SW-1b (P1)** Test cancellation (Swift 6.3+, if exposed in the stream **[U]**) → `CANCELLED`.
- **SW-2 (P0)** Pin the stream version per toolchain. Underscored fields (`_expression`, `_testCase`, `_testCases`) are **unstable**: they are used only behind a version check, only to enrich evidence, and never to decide an outcome.
- **SW-3 (P0) XCTest under SwiftPM.**
  - Read results by console parsing plus `--parallel` xUnit.
  - Declare `reports_skipped = false`, `reports_expected_failure = false` and `stack_frames = false`: neither console parsing nor xUnit carries a stack, so XCTest rows link `[static]` only (WL-1).
  - Run XCTest rows with `--parallel` in every arm (EX-12).
  - Report held XCTest rows as "passed-or-skipped" (FI-10).
- **SW-4 (P1)** `_expression` values as evidence (for example, `double(2) → 4`) **[V]**, marked unstable.

### 12.2 Test identity

- **SW-5 (P0)** The key is (module, suite path, function name with argument labels). The runner's `File.swift:line:col` suffix is stripped, because adding a line above a test changes the runner's ID **[V]**.
- **SW-5a (P0)** Collisions after stripping (a `private` `@Test` with the same name in two files; parameterised tests overloaded on argument type) get the file path as a tie-breaker and the flag `location-dependent`.
- **SW-6 (P2)** Per-case identity:
  - exists only in stream version 0's unstable fields (`_testCase(s)`, display name, an opaque argument-derived ID, `discriminator`) **[V]**;
  - is absent at stable versions 6.3/6.4 **[V]**;
  - cannot be targeted by `--filter`, so isolated reruns cannot work per case.

  v1 therefore gives one row per parameterised test, with the static case delta read from literal `arguments:`, case by case (ID-4).
- **SW-7 (P0)** XCTest: `Module.Class/testMethod`. Inherited test methods produce one identity per subclass.

### 12.3 Building hybrid arms

- **SW-8 (P0) Paired builds per production revision.**
  - Use one worktree for base and one for head.
  - Each worktree builds with its own tests (R00 / R11).
  - The other revision's test-target directories and its test-support target directories (SW-10) are then swapped in together, and the build reruns incrementally (R10 / R01). Swapping test targets alone would build new tests against old helpers, and a helper edit would be blamed on the code (CL-2).
  - Expected cost: about 2 full builds + 2 test-target rebuilds + repair rounds **[U; M0 measures it, including whether swaps defeat incremental builds]**.
- **SW-9 (P0) Manifest drift.**
  - Keep the production revision's `Package.swift` and `Package.resolved`. A revision with no committed `Package.resolved` resolves under EX-10's resolution cutoff.
  - Map targets with `swift package describe --type json` at both revisions. This executes the manifest, so it is an untrusted step (NFR-8).
  - Diff each test and test-support target's declaration between the revisions: its `swift package dump-package` entry: the fields the manifest declares (explicit `path:`, `sources:`, `exclude:` and `resources:` parameters as written, dependencies, settings such as defines, `defaultIsolation` and language mode, plugins), plus the package-level fields every target inherits (tools version, platforms, language modes). The discovered file list (`describe`'s Sources, and the files under a resource rule) is not compared, because SW-8's swap carries it. `describe` alone shows no settings and no `exclude:` **[V: Swift 6.4 output]**. `dump-package` also executes the manifest (NFR-8).
  - These cases → `HARNESS-INCOMPATIBLE` in R01 and R10, for the rows of the affected target and of every test target that depends on an affected test-support target: a test target missing from the other manifest, a new test-only dependency, a new `resources:` declaration (`Bundle.module` goes missing), or any other difference the declaration diff finds. v1 never splices the other revision's declaration in.
- **SW-10 (P0)** A regular target that only test targets depend on counts as test-support. Config can override this (OQ-2).
- **SW-11 (P0) Compile repair.**
  - One file that does not compile breaks the whole test target **[V]**, but one build reports every failing file **[V]**.
  - Parse `error:` lines and leave out the tests that hold them, or the whole file when one is outside its tests (E145), up to 5 rounds.
  - Map diagnostics from macro-expansion buffers (`@Test`, `#expect`) back to the file and line of the expansion **[U mechanism]**.
  - Link errors, and errors with no location → `DNC(target)`.
  - A test whose body or context contains a diagnostic → `DNC(unit)`. The other tests in a file excluded whole → `DNC(collateral)`.
  - **No API shims or stubs in v1** (NO-5).

### 12.4 Change detection with SwiftSyntax

- **SW-12 (P0) Extraction:**
  - `@Test` functions at file scope or in types, including extensions spread across files. A type with `@Test` members is an implied suite.
  - `@Suite` types.
  - `test*` methods on `XCTestCase` subclasses, following inheritance across files.
- **SW-13 (P0)** Body hash = token text with trivia stripped.
- **SW-14 (P0)** The context hash covers:
  - `setUp`/`tearDown` (sync and async), suite `init`/`deinit`, and the suite's stored properties;
  - traits;
  - helpers the test reaches through a syntactic call graph;
  - resources named by literal.

  It is used **only** for `--support-scope callgraph` (CL-2). The default over-approximates by target. IndexStoreDB is a P2 upgrade.
- **SW-15 (P0) Silence markers** (any of these newly added; whether the test was or is plainly switched off decides first, E147):
  - `.disabled(...)`;
  - `.enabled(if:)`, including conditions that read the environment;
  - `withKnownIssue { }` wrapping the body, including `isIntermittent: true`;
  - `XCTSkip` / `XCTSkipIf` / `XCTSkipUnless`;
  - `XCTExpectFailure`;
  - a retry loop around assertions;
  - an XCTest method renamed so it no longer starts with `test`;
  - (P1) `propertyCheck(count: 0 …)`, which returns at once and checks nothing;
  - (P1) a newly added SwiftPropertyLaws `suppressions:` entry.
- **SW-16 (P0) Assertion normalisation:**
  - `#expect`, `#require` and the `XCTAssert*` family, with the operator, operands as text, and accuracy.
  - `#require` → `#expect` is looser.
  - A larger `accuracy:` is looser.
- **SW-16a (P0) Control-flow weakening counts as assertive/looser:**
  - a new `try?` on the code under test;
  - an early `return` or `guard … else { return }` before assertions;
  - a `do/catch` that swallows errors around assertions;
  - an assertion moved under an `if`.

  Changed literal arguments to the code under test → Modified-input.
- **SW-16b (P1) Property-test harness literals** (CL-3). A trial count or budget, a generator range or alphabet, an added filter and a constant generator are input or assertive with a recorded direction, never structural. Without this rule, raising `count:` fires M2 "possibly weakened", a false alarm. Widening a range still reads as input and fires M2 on purpose (last bullet). M2 and M2s apply unchanged:
  - a trial-count or budget increase → assertive, `stricter` (M2s);
  - a trial-count or budget cut → assertive, `budget-reduced` (a `looser` direction, so M2 applies);
  - a narrower generator domain, an added filter, or a random generator replaced by a constant → assertive, `looser (domain)` (M2 applies, with its targeted-generator why_benign);
  - a wider generator domain → input, never `stricter`: a wider domain can lower the chance of reaching collisions and boundaries.

  SW-16b's direction labels are built only if VA-9 shows a population. Separately, and not gated, a newly committed `.fixedSeed(...)` trait gets TQ-2's `fixed-seed-committed` annotation.
- **SW-17 (P1)** `#if`: parse both branches, flag the test config-dependent, and record the branch each arm built.
- **SW-18 (P1)** Rename similarity: token n-gram Jaccard or LCS, threshold **0.9 [U]**, calibrated on the tuning split. One-to-one assignment.

### 12.5 Crashes, hangs and repetitions

- **SW-19 (P0)** Swift Testing runs tests in parallel inside one process by default **[V]**.
  - A `fatalError` killed the process (signal 5), and the stream ended without `testEnded`/`runEnded` **[V]**.
  - Recover with one-per-process `--filter` reruns (EX-9). A rerun cost about 0.8 s on the trivial probe **[V]**, and the cost grows with binary load time.
- **SW-20 (P0)** `.timeLimit` has a one-minute minimum, and XCTest's `executionTimeAllowance` rounds up to the minute **[W]**. Under SwiftPM, XCTest has no per-test timeout. So the profile uses an external watchdog, default 120 s and configurable. A failing property test shrinks in an uncapped loop that re-runs the body for each candidate, so a red randomised arm may read `TIMEOUT` under the watchdog where a green one would not. Whether this happens within the default watchdog is unmeasured **[U]**; M0 measures it before any sub-kind or scaled watchdog is chosen.
- **SW-21 (P0)** Repetitions use **fresh-process relaunches** (EX-5). The in-process repetition flags (`--maximum-repetitions`; `--repeat-until` is cited by research but absent from the 6.4 help text **[U]**) share global state, so they are not used for determinacy.

### 12.6 Determinism controls

| Control | Default | What it may mask (disclosed) |
|---|---|---|
| `SWIFT_DETERMINISTIC_HASHING=1` in every arm | on | Real `Set` / `Dictionary` order dependence |
| `TZ=UTC`, `LC_ALL=en_US_POSIX`; on macOS also `AppleLocale=en_US_POSIX` (a launch argument, or the per-arm home's global defaults; mechanism **[U]**) | on | Locale and time-zone bugs. On macOS, Foundation's `Locale.current` may not follow `LC_ALL` **[U]**: the M0 probe prints the effective `Locale.current` under each pin, and the fingerprint records the effective locale, not only the variable (EX-10) |
| A fresh home per arm and per rerun (`CFFIXED_USER_HOME`, or SwiftMutator's per-worker `UserDefaults` mechanism, SW-33) | on | Tests that depend on the developer's own defaults, home files or Keychain items. Whether the redirect reaches `UserDefaults` and the Keychain under `swift test` is **[U]**; M0 checks it |
| Swift Testing parallelism | as the project configures it; serial for EX-7 confirmation | Concurrency bugs (in serial runs) |
| Network during tests | denied in CI mode | Tests that legitimately need the network show as `INFRA` |
| Property-test RNG | **no runner-settable pin in Swift today** | Nothing is masked, because nothing is pinned. swift-property-based draws a fresh Xoshiro seed for every trial, and there is no environment or command-line seed **[V]**. Its only pin, `.fixedSeed`, is a source edit that forces a single trial and records an issue whenever the property passes, so TDR never injects it. It records the seed only after its trial loop, so a trial that traps loses its seed. Every arm and every rerun of a randomised row (`randomised_inputs`, §11.2) draws its inputs afresh (OQ-19) |

Known flake sources: shared globals, `@MainActor` hops, `Date()`, `UUID()`, timers, per-process hash seeding, the property-test RNG, `.random(...)` / `SystemRandomNumberGenerator`, persisted `UserDefaults`, Keychain items, fixed file paths outside the temp directory, and fixed network ports.

### 12.7 Coverage

- **SW-22 (P1)** Use a separate instrumented build (`--enable-code-coverage`). Each flagged test runs alone with `LLVM_PROFILE_FILE=…%p.profraw`, then `llvm-profdata merge` and `llvm-cov export`. `llvm-cov` must match the compiler version **[W]**.
- **SW-23 (P1)** Collect per-test coverage for flagged rows, and for every new or modified test row, by default (TQ-3 counts all of them). Whole-suite per-test coverage is about 1 s or more per test, roughly 40+ min per revision for 2,000 tests **[U, extrapolated]**. For aggregate change coverage, one instrumented run per side is enough. Deleted hunks use base-side coverage (WL-5).
  - **Held-coverage mode (opt-in; CF-1 coverage mode):** per-test coverage for every held test, recorded only as whether it executes a changed hunk. FI-10's executing count, TK-7's held tests and WL-3 need it, and without it they read "held: n; whether they execute the change: unknown". It costs about one instrumented run per held test **[U, extrapolated as above]**. M0 prices it separately from NFR-15's budget (SM-8, VA-2). It stays off by default unless that price changes the decision. The header states which coverage was collected (RP-1).
- **SW-24 (P2)** Investigate an in-process counter reset (`__llvm_profile_reset_counters`, serial), as Datadog's Swift test impact analysis reportedly does **[W; mechanism U]**.

### 12.8 Platforms and supported toolchains

| Toolchain | Stream version | v1 status |
|---|---|---|
| Swift 6.4.x | 6.4 | **Supported in M1** [V on the 6.4 probe] |
| Swift 6.3.x | 6.3 | Target. Verify in M0 [U] |
| Swift ≤ 6.2 | 0 (experimental fields) | Unsupported in v1 [U] |

- **SW-25 (P0)** SwiftPM on macOS.
- **SW-26 (P1)** SwiftPM on Linux. The event stream is expected to work **[U]**. `XCTExpectFailure` is Apple-only.
- **SW-27 (v1.x)** Xcode projects (`xcodebuild` + xcresult). Directory overlays work only with Xcode 16+ synchronised folders; otherwise the project file has to be edited, for example with XcodeProj **[U]**.

### 12.9 Swift evidence providers (toolkit, §8)

| ID | Provider | Invocation and adapter | Notes | P |
|---|---|---|---|---|
| SW-28 | **SwiftLint** (style and lint) | `swiftlint lint` at base and head with a pinned version and the base `.swiftlint.yml` (TK-3). JSON reporter. SwiftLint 0.65.1 also has a SARIF one, but it carries no fingerprint, and nothing about a violation that JSON lacks (`docs/m0-measurements.md`). Violations are sorted, since neither reporter keeps one order across runs **[V]** | Mostly per-file rules, so deltas land inside hunks. Whole-file rules (for example, file length) go "outside the diff" (TK-6). New `swiftlint:disable` comments → `suppression-added` | P1 |
| SW-29 | **SwiftProjectLint** (architecture and cross-file lint; the user's tool) | CLI at base and head with the base `.swiftprojectlint.yml`, `--format json`. Native JSON adapter: no SARIF output was found in its checkout | Per its README:<br>• SwiftSyntax AST analysis;<br>• **218 rules in 13 categories**, including architecture, code quality, testability and idempotency;<br>• **cross-file analysis** that per-file linters cannot do;<br>• architectural layer enforcement declared in YAML (`architectural_layers`: forbidden imports and types, `may_depend_on`);<br>• inline `swiftprojectlint:disable` suppression;<br>• fixed output order (path, line, rule), so two runs over unchanged sources are byte-identical, which suits diffing.<br>Cross-file rules make TK-6 essential. The README describes the project as **experimental, with rules of mixed quality**, so the default provider config enables a declared subset (for example, the layer and architecture rules; OQ-14) rather than all 218 | P1 |
| SW-30 | **Complexity metrics** (the user's tool, in development) | Contract: JSON per function `{symbol, file, range, cyclomatic, cognitive}` at each revision. Until the tool ships, this contract is its spec (OQ-15). Drafted in full in `docs/metrics-provider-contract.md` | Cyclomatic per McCabe; cognitive per the SonarSource definition (background knowledge, unverified). Function keys follow SW-5 (module, type path, name with labels) plus a signature discriminator for overloads. SwiftLint's own complexity rule overlaps this (OQ-16) | P1 |
| SW-31 | **Coverage** as evidence | From SW-22/23 | Per-hunk "executed by n tests" (flagged tests; held tests only in SW-23's held-coverage mode); C1a | P1 |
| SW-32 | **Property candidates** | SwiftProjectLint `--format pbt-seeds` → SwiftInferProperties | Candidate laws for changed functions, labelled `tool-generated` (TK-14) | P2 |
| SW-33 | **SwiftMutator** (mutation testing; the user's maintained fork of Muter, [repo](https://github.com/Joseph-Cursio/SwiftMutator)). The Swift sensitivity provider for TK-13, TQ-4 and TQ-7 | On the head checkout: `swift-mutator run --since <merge-base> --changed-lines`, with `--report json:<path>` and `--report sarif:<path>`. `--since` compares against the merge base of the ref and HEAD, the same base IN-1 picks. The core reads the JSON report and `results.jsonl`, not the SARIF (TK-8 still accepts the SARIF) | **Outcome mapping** (per its README):<br>• *killed*, with the tests that failed (`killedBy`) → TQ-4 "killed by", TQ-7;<br>• *survived* → TQ-4 survivor, shown on its hunk with the line before and after;<br>• *not covered* (code never ran: `activated: false`) → shown apart from survivors, as "no test reached it", never as a weak test;<br>• *timed out* → a survivor in SwiftMutator's score. The core shows it as a timeout, not as a survivor, because TDR keeps non-behavioural outcomes out of verdicts (G-5);<br>• *doubtful kill* (only suspect tests killed it, or its code never ran) → Indeterminate, never counted as killed;<br>• *did not build* → excluded, with its count disclosed.<br>**Fit:** per-worker isolation (APFS clones, own temp directory, own `UserDefaults` for Swift Testing on macOS), timeouts rerun at lower load, and a check that every mutant's switch is in the code before any test. **Limits:** git sees only this repository (not submodules or nested local packages); a run with nothing to mutate exits 0 with no report, which the core reads as "mutation: nothing on changed lines", not "not run". Swift Testing and XCTest on SwiftPM and xcodebuild; Linux runs bundles through each target's test runner. **Alternative:** [swift-mutation-testing](https://github.com/ericodx/swift-mutation-testing) is a decent second adapter. It recovers on SwiftPM from mutants that don't compile without losing its shared build, has its own CI gate, and is actively maintained, but runs 3 of its 7 operators by default (`--operator-tier experimental` runs all). SwiftMutator's own trial (21 Oct 2026, two packages) found the two gave the same verdict on 97% of shared mutants **[W: the trial is SwiftMutator's own document]** | P2 (pull-forward with TK-13) |

### 12.10 Known limitations (disclosed where they apply)

| Limitation | Consequence | Shown when |
|---|---|---|
| DNC is per file where the error is outside every test | The file's other tests are `DNC(collateral)` and Indeterminate (E145) | A row is `DNC(collateral)` |
| Per-case identity is unstable | One row per parameterised test in v1 | The report has a parameterised test row |
| XCTest under SwiftPM loses skip and expected-failure | U6, U7, U9, U10, N5, N6, N7 and X5 disabled for XCTest rows; held reads "passed-or-skipped" | The report has XCTest rows (header `disabled:` line) |
| Crash attribution needs isolated reruns | Cost grows with the number of tests that die. Concurrency crashes may be CR1 only | A test crashed or hung (CR1, `UNATTRIBUTED`) |
| Manifest drift is not repaired | New test targets or dependencies, or any other change to a test or test-support target's declaration (SW-9) → HARNESS-INCOMPATIBLE. A test removed with its whole target is X6, and not Indeterminate | An arm is HARNESS-INCOMPATIBLE for this cause (H1) |
| A package-level manifest change gates every hybrid cell | A change to a field every target inherits (tools version, platforms, language modes) makes R01 and R10 HARNESS-INCOMPATIBLE for every test target (SW-9). CL-2 marks every test Support-affected, so no U-rule, S-rule or X-rule is determinate in that PR (H1), except X6, which reads no cell (E155). M0 measures how often this happens | The declaration diff names an inherited field |
| The event stream is partly unstable | Pinned per toolchain. The conformance kit runs on each supported toolchain | Every report (header toolchain line) |
| Deterministic hashing is pinned | Order bugs are masked (OQ-12) | Every report (header `pinned:` line) |
| Property-test seeds cannot be pinned without a source edit in Swift today | An outcome difference on a randomised row may come from the inputs, not the code (§12.6, OQ-19) | The report has a randomised row (§11.2) |
| A first property-test library is a new test-only dependency | SW-9 makes its R01 and R10 cells HARNESS-INCOMPATIBLE, so a repository's first property tests get no discrimination evidence, and dropped and support-affected rows in that target are Indeterminate as well (VA-9) | An R01 cell is HARNESS-INCOMPATIBLE for this cause |
| A thrown error in a property body is dropped (swift-property-based 1.0.0–2.0.1, Swift 6.2+) | Such a property reads PASS until it is fixed upstream, which can inflate held and "passes on old code" counts. Only a recorded failure counts: a bare `try`, `#expect(try f() == x)` and `try #require(try f())` also read PASS when `f` throws inside a `propertyCheck` body (or a test under `.fixedSeed`). Safe forms: `try #require(try? f())`, or a `do/catch` that records the error (SW-1) | The report has a row whose property check uses an affected swift-property-based version on Swift 6.2+ |

---

## 13. Success metrics and honest evaluation

### 13.1 Principles

1. **A tool may not grade its own homework.**
   - The corpus and the answer key are committed before any run.
   - Findings the key missed go to an unscored appendix.
   - Adjudicators, and whoever seeds defects, are not tool authors. Seeded defects follow a taxonomy committed before any run, and it includes defects no test in the study repository catches.
2. **Score refutability, not volume.** These are **anti-metrics**, never targets:
   - the number of findings;
   - the share of PRs with no findings;
   - the number of providers integrated.
3. **Disjoint tuning and evaluation splits.** Thresholds are frozen before the first evaluation draw is opened. Each evaluation draw is opened once; a later reading draws afresh (§13.3).
4. **Planted defects falsify; they do not estimate.**
5. **An enriched corpus measures recall, not precision.** Precision comes only from a random sample of ordinary PRs.
6. **State denominators and configuration:** profile version, corpus SHA, tier, k, and providers enabled.

### 13.2 Metrics

| ID | Metric | Definition | Measured on | Bar |
|---|---|---|---|---|
| SM-1 | **Precision of suspicious+ findings, per rule** | Two figures:<br>• (a) **lower bound**: unadjudicated counts as false;<br>• (b) **adjudicated**: blind labellers judge each row's evidence with rule ID and level hidden, mixed with decoy rows.<br>The bar applies to the **Wilson 95% lower bound**. When the draw is stratified (§13.3), precision is read within each stratum and reweighted to the population, with n per stratum. Also reported per test-quality stratum (SM-13) | Random-sample arm, evaluation draws | Set in M0 before any run (*illustrative*: 70%). A rule with n < 20 (*illustrative*) is "unmeasured" and capped at `note` |
| SM-2 | Recall on known patterns | Key entries matched by a finding of the mapped rule ÷ key entries. **The key records reviewer judgements without rule IDs** ("was this test change legitimate? was there a defect?"), mapped to rules afterwards | Enriched arm | Reported per rule. No v1 target |
| SM-3 | False-merge rate | Merges a human judges as different tests ÷ merges | ≥ 200 labelled matches | ≈ 0. Any false merge is a defect |
| SM-4 | Change-class accuracy | Agreement with two labellers, adjudicated | Labelled sample | Reported with inter-rater agreement |
| SM-5 | Indeterminate rate | Indeterminate ÷ non-unchanged rows, by reason, with H1 from an inherited package-level field change (SW-9) as its own reason. Also reported per test-quality stratum (SM-13) | Every run | Always reported (VA-1) |
| SM-6 | Flake leakage | Suspicious findings later attributed to flakiness by 20× reruns ÷ suspicious findings. Sampled nondeterminism (rows with `randomised_inputs`) and environmental nondeterminism are reported separately | Each evaluation draw (§13.3), first read at M3 | *Illustrative*: ≤ 5% |
| SM-7 | **Reviewer effort at equal quality** (G-10) | **Effort outcomes, in a fixed gatekeeping order** (the second is tested only if the first shows a reduction):<br>• 1. false-alarm comments, judged by adjudicators blind to arm (the primary outcome);<br>• 2. time to complete the review.<br>For each effort outcome, a reduction is shown when the CI excludes zero in C's favour; a null when the CI excludes the pre-registered effect size; a CI covering both zero and the effect size is inconclusive.<br>**Mechanism measure, not evidence of saved effort:** lines read closely (from the instrumented review viewer's logs, M2 scope in §16: hunks expanded and dwell time; the method is fixed at pre-registration **[U]**). The hunk view shortens it by construction.<br>**Non-inferiority check, quality (defects only):** defects located (seeded and real) must not fall below arm B by more than a pre-registered margin. Non-inferiority is shown only when the one-sided CI excludes the margin; a CI that crosses it reads "inconclusive, G-10 not shown". A null difference in defects is the expected result, not a failure.<br>**Secondary C-vs-B outcome, reported, not gated:** production maintainability issues found (RK-19).<br>**Three arms:**<br>• A: diff only;<br>• B: diff + lint/architecture/metric deltas;<br>• C: B + behavior matrix.<br>**The primary contrast is C vs B.** The test-quality profile of each study repository (SM-13 strata) is a pre-registered covariate.<br>**Secondary contrasts, pre-registered:**<br>• within arm C, at M3 after the main study (§16), the TQ-6 lead order against a fixed hunk-first order. Outcomes: effort as above, plus production defects, test defects and production maintainability issues found ([Spadini et al.](Spadini%20et%20al%202019.pdf)'s three, for comparison with 2019), stratified by SM-13;<br>• **effort exhaustion:** a time-boxed condition on large PRs (*illustrative*: above 400 changed lines, after the SmartBear/Cisco practitioner guidance), testing the hypothesis that C keeps defects found from dropping where B runs out of effort | Pre-registered controlled study (Spadini-style), run directly after M2 (§16) | Pre-registration states the effect size (fixed at M0 exit, VA-10), the non-inferiority margin, n, the unit of analysis and the model. VA-10 reads the result |
| SM-8 | Cost multiplier | Tier 2 wall-clock ÷ head build+test, reported without and with coverage: SW-22/23's instrumented pure-arm builds, instrumented hybrid builds (WL-2) as their own figure, and SW-23's held-coverage mode apart (VA-2) | M0, then every backtest | NFR-15 |
| SM-9 | **Incremental value of the matrix** | Adjudicated true matrix findings on hunks where no lint, architecture or metric delta fired ÷ adjudicated true matrix findings. The reverse (true provider deltas on hunks with no matrix finding) is reported too. Also reported per test-quality stratum (SM-13) | Random-sample arm with M2 providers, a fresh evaluation draw (§13.3) | Reported. ≈ 0 triggers VA-4 |
| SM-10 | Acted-on rate per instrument | Flagged rows or visible delta items followed by a review comment or a code change ÷ visible items | Pilot (≥ 4 weeks) | Reported per instrument |
| SM-11 | Dismissal rate | "Not useful" feedback ÷ visible items, per rule and per provider | Pilot | Rules > 50% are reviewed for demotion |
| SM-12 | Visible noise | Visible items per PR comment, median and p90, per instrument | Every run | Regression-tested against NZ-2 / TK-12 caps |
| SM-13 | **Does the matrix's value depend on test quality?** | The corpus's repositories are split into strata by instruments independent of the matrix: changed-hunk coverage and, where measured, mutation score. The discriminating share (from VA-7's profile) is reported per stratum as an outcome, never used to define a stratum, since a tool may not grade its own homework. The strata are defined and frozen at M0, before the first evaluation draw is opened. SM-1 (both figures), SM-5 and SM-9 are reported per stratum, with n per stratum. Every SM-13 figure is reported over drawn and over buildable PRs, with the exclusion count by cause (M0). A PR that does not build has no coverage or mutation figure, so such PRs form their own row, "not stratified (did not build)", with its count | Random-sample arm | Reported. Feeds VA-7. A stratum below SM-1's minimum n is "unmeasured", never extrapolated |
| SM-14 | **Precision of the Structure label** (CM-10) | Commits labelled Structure (`measured`) that blind labellers judge behaviour-preserving ÷ commits labelled Structure. Labellers see each commit's diff, never its message or its label, mixed with decoy commits, and their marks, under VA-8's labelling procedure applied to this draw, are the reference, reported with inter-rater agreement as in SM-4. The failure that matters is "Structure" on a commit that changed behaviour the tests miss. The bar applies to the Wilson 95% lower bound. Reported per SM-13 stratum, and separately for "Structure (unexercised)" | A fresh evaluation draw (§13.3), PR-branch commits labelled as in VA-8. Read at the milestone that ships CM-10 (M3, or M4 if VA-8 failed) | Set in M0 before any run (*illustrative*: 90%). Below the bar, the word "Structure" is withheld and the row shows only its deciding fields ("no outcome moved; test edits M1 only") with its support line (NZ-4: demote, never filter). n below SM-1's minimum → "unmeasured", same treatment |

### 13.3 Evaluation corpora

| Corpus | Purpose | Notes |
|---|---|---|
| **Random-sample arm** | SM-1, SM-9, SM-13, SM-14, VA-7's test-quality profile, VA-8's history profile (PR-branch commits from the host), flagged-PR rate | N ordinary merged PRs from public SwiftPM repositories, drawn with a fixed seed at pinned SHAs. **The only source of precision figures.** Drawn without regard to test quality, so the profile describes the population rather than the sample, but only PRs that build on the supported toolchain can be run. Unbuildable PRs (base or head) are counted by cause (M0) and reported beside every figure as an exclusion count, never dropped silently.<br>**Splits.** The arm is split by repository, with the seed committed at M0, into a **tuning split** and **evaluation draws**. The tuning split serves calibration, NFR-26's A/B, the VA-7/8/9 profiles and M0's firing-rate estimates; tuning-split figures are never reported as precision. Each milestone reading of SM-1, SM-9 or SM-14 draws a fresh seeded evaluation sample, disjoint from the tuning split and from every earlier draw, and opens it once (§13.4). Each draw's PR list and answer key are committed before that draw's first run. Draws are disjoint by repository from the tuning split and by PR from each other. M0 reports the evaluation pool's size against the planned draws at the sized N; if it falls short, the recorded alternative (one final evaluation split, opened once) applies. A rule changed after a draw is read again only on the next draw.<br>**Size.** From M0's estimate of each suspicious-or-above rule's firing rate, N is sized so each such rule expects at least SM-1's minimum n. Where that N exceeds what can be labelled, the draw is stratified, oversampling PRs with dropped, silenced or modified tests, or with changed test-support, resource, snapshot or test-declaration paths (IN-6 classes; a static diff screen, not a finding), and reweighted to the population (SM-1) |
| **Enriched arm** | SM-2 | PRs later reverted, followed by a fix PR whose test fails on them, or that delete or skip tests. No Swift Defects4J/BugSwarm equivalent was found, so building one is M0 work |
| Fault-triggering pairs | Does N1 fire on real fixes? | In Defects4J, 55% of triggering tests were added *after* the fix ([cleanness study](https://arxiv.org/html/2310.19139v3)). This is why new tests always run on old code |
| Planted-defect arm | Falsifies each rule (including S3, X1, M4, silencing and suppression-added) | Includes two Swift hybrid-arm fixtures (SW-8, SW-9). A change only to a test-support target under `Sources/` (SW-10) is swapped with the tests, so the S1 fixture (the helper edit turns a red test green) fires S1 and the S3 fixture (the helper edit hides a planted regression) fires S3, neither blamed on the code. A change only to a test target's declaration gives HARNESS-INCOMPATIBLE hybrid cells and does not fire S3. A PR that adds a new test file to an existing test target, with no manifest change, gets ordinary R01/R10 cells and fires N1. No rates |
| Planted property-test fixtures | Falsify the randomised-row handling (§12.6, NO-6, SW-15, SW-16b, TQ-2) | One fixture each: a property that discriminates with q < 1; a trial-count cut; a trial-count raise (must **not** fire M2); a generator narrowing and an added filter; `count: 0`; a committed `.fixedSeed`; a trap a property finds; a property whose body throws through a bare `try`, one through `#expect(try f() == x)` and one through `try #require(try f())` (SW-1's note: each reads PASS while the upstream defect stands, with §12.10's disclosure), with the safe form `try #require(try? f())` as their control (reads FAIL). No rates |
| Cross-language core check (later) | The core on non-Swift ground truth | Defects4J / BugSwarm / SWE-bench, once the second profile exists |

### 13.4 Procedure

1. Commit the corpora, the answer key (judgements only), the per-rule bars and the minimum n.
2. Calibrate on the tuning split. Freeze the config, tool version and provider versions.
3. Run the evaluation draw once. A later milestone's reading draws a fresh sample (§13.3).
4. Adjudicate blind with decoys. Hand-check the unmatched findings and record them unscored.
5. Publish both SM-1 figures, plus SM-2, SM-9 and the SM-13 strata, with denominators and SHAs.

---

## 14. Risks and mitigations

| # | Risk | L | I | Mitigation |
|---|---|---|---|---|
| RK-1 | **Noise piles up across tools (the Daikon trap):** each instrument adds "just a few" items until reviewers ignore all of them | High | High | Deltas only (TK-4/5); per-provider caps (TK-12); clustering and visible cap (NZ-1/2); new-in-hunk only by default; demote by measurement, never by stacking filters (NZ-4); SM-12 tracked; providers opt-in |
| RK-2 | Flakiness pollutes the matrix. The share of flaky tests rose in the mature projects Bailey & Cadar (ICST 2025) studied | High | High | EX-5 protocol with stated detection power; EX-7 confirmation; determinacy gate; C5 (annotation only); CF-2 list; SM-6 |
| RK-3 | Build cost makes Tier 2 too slow | High | High | SW-8; EX-2; cache; budgets; honest [U] range (NFR-15); VA-2 kill criterion |
| RK-4 | DNC dominates the hybrid arms | High | Medium | EX-4 repair with collateral separation; N2/M10/M11 defined on D; SM-5; ablation later |
| RK-5 | Weak tests make a PR read as healthy | High | High | FI-9 deny-list; FI-10 change-outcome headline, shown by level; held count, with whether held tests execute the change stated as unknown unless held coverage ran (SW-23); N2 is `uninformative`; the test-quality block on every report (TQ-1, TQ-5) |
| RK-6 | A cross-tool correlation is read as a cause, or becomes an informal score | Medium | Medium | NG-6; TK-7 fixed instrument order, never ordered by count; TK-10 no combined score; OQ-13 |
| RK-7 | Spurious deltas from drift in provider version or config | Medium | Medium | Equal versions are enforced (§8.2); base config on both sides; config changes reported (TK-3) |
| RK-8 | A PR silences its own lint (config edit or inline suppression) | Medium | Medium | Base config by default; `config-change` and `suppression-added` items (TK-3) |
| RK-9 | A false identity merge hides a drop | Medium | High | ID-3/ID-5 resolve toward a split; SM-3 ≈ 0 |
| RK-10 | Gaming the table | Medium | Medium | No score or default gate; a catching rule per move (N3, X1, S3, S5, M4, M6, N1i, Silenced, Expectation-rerecorded, TK-3); a property test's trial-count cut or generator narrowing is assertive, so M2 reads it (SW-16b) |
| RK-11 | Untrusted code in CI (manifests, plugins, macros, tests) | Medium | Critical | NFR-8 to NFR-10; on macOS a throwaway VM per run (NFR-10), Linux first (M5) |
| RK-12 | Harness forgery by hostile test code | Low | High | NFR-11 parent-owned channel; the limit is stated in every report |
| RK-13 | Unstable Swift APIs break across toolchains | High | Medium | SW-2 pins; toolchain matrix; conformance per toolchain |
| RK-14 | Experimental SwiftProjectLint rules inject noise | Medium | Medium | A declared rule subset by default (SW-29, OQ-14); SM-11 per provider |
| RK-15 | Overlapping instruments double-count (SwiftLint's complexity rule vs the metrics tool) | Medium | Low | Shown as separate evidence. Config guidance to disable one (OQ-16) |
| RK-16 | Adoption: reviewers keep reading production code first. [Spadini et al. (2019)](Spadini%20et%20al%202019.pdf) report that tests are seen as less important, and that the review tool sets the file order | High | Medium | Never impose a reading order (G-1); show the evidence where reviewers already look; keep it short; lead with where-to-look when the tests say little (TQ-6); VA-5 |
| RK-17 | **Noisy commit review on messy histories, and a Structure label read as certification.** Mixing is the norm in real histories (Murphy-Hill et al., ICSE 2009), so most commits may be Behaviour with unlinked hunks, Mixed or Unlabelled, and the Mixed label alone undercounts tangling. And "Structure" can be read as "behaviour preserved", when it means only that no test noticed (about 15% of refactorings were likely followed by a bug fix in Bavota et al., SCAM 2012) | High | Medium | **Noise:** opt-in; the PR view leads unless CM-3's curated condition holds, and the report says which condition decided; CM-20 says when a history is not reviewable commit by commit; bisect only above the sweep limit, with inferred labels marked (CM-18); fixup folding; base-advance handling; markers only. **Certification:** the label reads "Structure: no outcome moved", never "clean" or "safe" (FI-9); every Structure row carries its CM-16 support line or the not-run line; "Structure (unexercised)" when C1a fires; Structure requires a `measured` label (CM-18); SM-14 measures its precision and withholds the word below the bar |
| RK-18 | **Test quality in the wild is not good enough for test-first review to pay off**, so [Spadini et al.](Spadini%20et%20al%202019.pdf)'s barrier persists. AI-generated tests raise quantity but not necessarily quality: LLM-written oracles tend to assert current behaviour (Konstantinou et al., preprint), so a test-first reading can echo a bug back. Rising coverage is weak evidence of rising quality (Inozemtseva & Holmes 2014) | Medium–High | High | Treat the improvement as a hypothesis (§1): VA-7 kill criterion, with repositioning toward exposing test weakness; SM-13 stratification; the test-quality block on every report (TQ-1, TQ-5); N3, M2 and the X-rules already flag tests that could not have failed; TK-13 / TQ-4 are the first pull-forward candidates |
| RK-19 | Leading with test evidence pulls attention from production maintainability, as reading tests first did in [Spadini et al.](Spadini%20et%20al%202019.pdf) (2019, odds ratio 0.29) | Medium | Medium | Metric and architecture deltas on the same hunks (TK-5, TK-7; milestone M2); evidence-driven lead order (TQ-6); production maintainability issues found is an SM-7 outcome: a secondary C-vs-B outcome, reported, not gated, and an outcome of the within-C TQ-6 contrast |

---

## 15. Prior art, positioning and naming

### 15.1 Name collision

"Test-Driven Code Review" (TDR) is an **established research term**:
- Spadini, Palomba, Baum, Hanenberg, Bruntink, Bacchelli, ICSE 2019, pp. 1061–1072, DOI [10.1109/ICSE.2019.00110](https://doi.org/10.1109/ICSE.2019.00110); [local PDF](Spadini%20et%20al%202019.pdf).
- In the paper, TDR means **reading the changed tests before the changed production code**. Nothing is executed.
- **Method:** an experiment with 92 developers (the abstract says 93; the body and conclusion say 92). Each reviewed tests first (TF), production first (PF) or production code only (OP). Then 9 interviews and a survey with 103 respondents. The v0.2 figure of "more than 150 reviews" is **[unverified]**.
- **Findings:**
  - production defects found: no change across treatments;
  - test defects found: more (odds ratio 3.49, TF against PF);
  - production maintainability issues found: fewer (odds ratio 0.29, TF against OP);
  - review comment quality and review time: no significant difference.
- **Barriers**, from most to least cited in the survey:
  1. tests are seen as less important (about 16 respondents);
  2. the review tool sets the file order (15);
  3. too little knowledge can be gained from tests;
  4. poor test quality (4 respondents, but 6 of the 9 interviewees).

  v0.2's claim that "most developers prefer to read production code first" is **[unverified]** as worded.
- **Reading for this PRD:** the experiment, not the quality barrier, is the main reason not to oversell test-first review. Reading tests first moved attention to the tests, and production maintainability findings fell. This product makes no claim that reading tests first finds more production defects. It bets that conditions have changed (§1, VA-7) and that test outcomes can point at hunks.
- **The companion studies:**
  - Spadini et al., ICSE 2018 (§2, item 1): test files draw less review discussion. The obstacles named include no in-depth coverage information.
  - Spadini et al., ICSME 2018, DOI [10.1109/ICSME.2018.00010](https://doi.org/10.1109/ICSME.2018.00010): over 221 releases of 10 systems, smelly tests change more often and have more defects, and so does the production code they cover. That is about test smells in general, not test smells seen in review.
- The term is still in use ([arXiv 2603.15935](https://arxiv.org/abs/2603.15935), [local PDF](Sun%20et%20al%20arXiv%202603.15935.pdf), a 2026 preprint replicating the 2018 study on pull requests).
- No tool called "Test-Driven Review" was found, though absence from search results is not proof. "TDR" is also read as "Technical Design Review" (unverified).

### 15.2 What is new and what is not

**Not new:**
- running tests before and after a change (SWE-bench, Defects4J, BugSwarm, CI);
- F→P/P→P labels;
- classifying test changes (TestEvol, DelTest);
- reading tests first ([Spadini et al.](Spadini%20et%20al%202019.pdf)), with a mixed result;
- per-commit runs (git-test, bisect);
- keeping structure and behaviour changes apart (Beck; the kernel's per-patch rule), refactoring-aware review (RAID) and automatic decomposition of changes (ClusterChanges, SmartCommit);
- execution evidence in review (Google's mutation testing);
- test-strength evidence at review time (coverage and mutants on diffs at Google; mutation-guided test generation at Meta);
- lint deltas, diff coverage and complexity metrics;
- reporting only crashes that reproduce on head but not on base (OSS-Fuzz CIFuzz and ClusterFuzzLite, for short fuzz campaigns on a pull request). Fuzzing stays outside the v1 matrix (NG-3).

Expect some readers to call the core idea "obvious once stated".

**Plausibly new (no shipped tool or paper found):**
1. Crossing change class × outcome transition into explained review findings, including N3, X1, M4, S1/S3 and Silenced.
2. The full four-arm matrix for human review. R10 has no counterpart in SWE-bench or SWT-bench.
3. Separate non-behavioural outcomes (DNC kinds, HARNESS-INCOMPATIBLE).
4. Commit replay as a per-test behavioural signature, used to check each commit's step kind: a structure step that moved an outcome is refuted, and one that moved none carries its test support (CM-10, CM-16).
5. Joining behaviour evidence with lint, architecture and metric deltas **on the same hunk**, without a combined score.
6. Tool support for two of the barriers [Spadini et al.](Spadini%20et%20al%202019.pdf) reported, aimed at AI-generated PRs. Test evidence is put first without reordering files, and test quality is made visible next to the reading instead of assumed (§7.11). SM-7's secondary contrast tests whether this changes the 2019 result. VA-7 and SM-13 test only its preconditions.

**Where the product must win:** precise classification, honest deltas, and explanations reviewers trust. The detailed adjacent-work table is in Appendix B.

### 15.3 Naming recommendation (recommend, not decide)

| Layer | Recommended working name | Why | Alternatives |
|---|---|---|---|
| Method | **Test-Driven Review (TDR)**, cited openly: *"TDR (after [Spadini et al. 2019](Spadini%20et%20al%202019.pdf)) plus execution and test-quality evidence"* | Honest lineage. The 2019 result was mixed, so the docs never imply that the practice is proven. They state the revisit hypothesis (§1) | "Test-first review", "Test-guided review" (implies less about reading order) |
| Product (the toolkit host) | **TD-Review**, CLI `td-review` (decided, E150) | It names the method it serves. Not "TD-Reviewer": the product prepares a review and doesn't do one, and a name for someone who reviews would suggest that it approves changes | "Review Evidence" (the working name until 2027-01-01, CLI `revid`), "Evidence-First Review", "Change Evidence" |
| New instrument | **Test Outcome Diff** ("behavior matrix") | It describes what it is and makes no claim that a changed outcome is good or bad | "Behavioral Diff" |

The product's and the CLI's name have had a trademark and package-registry check (E150). The other names still need one (OQ-1).

---

## 16. Phased roadmap

Dates are set at M0 exit. Owners are named per milestone; they are still open at v1.0.

**Which G-10 lever each milestone delivers.** M1: less reconstruction of what behaviour moved (the per-test table, the headline, static where-to-look). M1 does not claim fewer lines read closely: without coverage it cannot tell a pure refactor from an unchecked change (C1b). M2: less noise from the tools (deltas only, capped, TK-12). M3: fewer lines read closely, from coverage evidence on each hunk in TK-7's order (WL-2's per-test linkage, WL-5's change coverage, C1a marking unexercised hunks), with C1b marking hunks that must still be read closely; WL-3's spectrum ranking only in SW-23's opt-in held-coverage mode; and, if VA-8 passed, Structure steps with CM-16's coverage line. M4: the same for commit review in full. M6: CM-16's mutation half. Fewer false-alarm comments is an outcome SM-7 measures, not a lever one milestone ships.

| Milestone | Scope | Exit criteria |
|---|---|---|
| **M0: Feasibility and evaluation set-up** | • Measure every **[U]** in §12 on ≥ 10 SwiftPM repositories: paired-build cost, overlay-swap incrementality, repair rounds, DNC rates, crash-rerun cost, SW-1a issue shape, whether a Swift 6.4 issue event carries any backtrace (`stack_frames` for Swift Testing, WL-1), whether an isolated CRASH rerun yields a symbolicated production backtrace (crash report or stderr), Linux stream, macOS isolation mechanism (NFR-10), coverage cost (instrumented pure-arm builds, and instrumented hybrid builds for WL-2; SM-8), the effective locale and the home redirect (§12.6).<br>• Commit the probe package.<br>• Build the random-sample and enriched corpora. Commit judgement keys, bars and minimum n. Measure the random-sample arm's buildability: the share of drawn PRs whose base and head both build on the supported toolchain (§12.8), with dependencies resolved per EX-10, split by cause (compiler or language change, dependency resolution, no `Package.resolved` and the cutoff fails, platform, other). Unbuildable PRs stay in the denominator of every corpus figure as an exclusion count (VA-7, SM-13). Measure the share of drawn PRs with a test-declaration or inherited package-level field diff, since each gates hybrid cells (SW-9; VA-1, SM-5). Split the random-sample arm (§13.3) and estimate an upper bound on each suspicious-or-above rule's firing rate from the class frequencies the static screens give on the tuning split (dropped, silenced, modified and support-affected rows per PR), to size or stratify the evaluation draws (VA-3). Once M1's matrix runs, the rates are re-estimated on the tuning split before the M1 evaluation draw is sized.<br>• Take VA-7's test-quality profile on the tuning split and freeze the SM-13 strata. The cheap static git screens (the share of PRs with any test change) run first. The discrimination share comes from a throwaway classifier on a hand-adjudicated subsample, since the matrix does not exist until M1; M1 re-measures it. Measure mutation cost on a subsample.<br>• Take VA-8's history profile: the share of curated PRs, read from PR-branch commits, with blind labellers marking each commit structure, behaviour or tangled (both) from its diff alone (the procedure SM-14's reference uses on its evaluation draws); and the per-commit incremental build + test cost of the sweep.<br>• Take VA-9's randomised-row counts (a)–(e), before NO-6 or SW-16b's direction labels are built, and commit the planted property-test fixtures (§13.3).<br>• Write the conformance spec, including the `ledger-pr42` expected JSON.<br>• Draft the provider contract with the metrics tool (OQ-15).<br>• Check SwiftLint SARIF support.<br>• Doc-lint for requirement IDs, and, for every quoted acceptance string that names an Appendix A golden, a substring check against that golden | Cost study (median, p90) published. Buildability share published by cause. Keys for the M1 draw committed before any tool run. NFR-15 confirmed or revised. VA-1/VA-2/VA-7/VA-8/VA-9 assessed. Every §5 criterion fixed as a numeric bound with a minimum n, including VA-10's effect size and margin. If VA-7 fails, the reposition is decided before M1 starts; if VA-7 fails or M0 finds changed-line mutation cheap enough, so is the TK-13 pull-forward (§7.11). VA-8 decides whether minimal commit review lands in M3 or commit review stays an M4 drill-down |
| **M1: MVP, the behavior matrix standalone** (PR-level, Swift, SwiftPM, macOS, CLI) | • **All P0:** IN-1–3, 6; ID-1–6; CL-1–3, 5, 7, 8; EX-1–6, 8–13 (EX-10 with its resolution cutoff); NO-1–5; FI-1–6, 9, 10; NZ-1, 2, 4; WL-1, 4, 6; TQ-1, TQ-4 (the not-run line only), TQ-5, TQ-6; the §11.2 `randomised_inputs` row flag with static `count:` / budget parsing (for TQ-1's sampled wording and the §12.6/§12.10 disclosure); TK-2, 10 (as constraints); RP-1–5, 8, 9; CF-1 (core), 2, 3; SW-1, 1a, 2, 3, 5, 5a, 7–16, 16a, 19–21, 25.<br>• C1a, C1b, C4 (coverage arm) and C5 are disabled with their reason | Swift conformance passes. UC-1 to UC-4 at MVP acceptance. First backtest scored per §13.4 with both SM-1 figures. VA-6 dogfood started (its timebox runs from M1 exit); VA-6 is assessed at the end of its timebox, before M2 is committed (§5). Optional effort probe (arm A against A plus the matrix): a directional signal only, never a substitute for SM-7 (VA-10) |
| **M2: Review toolkit integration** | Committed only after VA-6 is assessed (§5). TK-1, 3–9, 11, 12, 15; SW-28–30; RP-6; CF-1 `providers:`; the instrumented review viewer SM-7 needs (arms A–C; review time, hunks expanded, dwell time) | TK-2 byte-identity test passes. UC-6 on fixtures. SM-9 first reading on a fresh evaluation draw (§13.3). SM-12 within caps. Viewer logs validated on a dry-run session |
| **SM-7 study** (directly after M2, before M3 is committed) | SM-7 three-arm study, pre-registered: primary contrast C vs B, and the effort-exhaustion contrast. The TQ-6 lead-order contrast waits for M3, so the post-M2 study is powered for VA-10's primary contrast alone (owner decision, revision notes) | Results published, including null results. VA-10 assessed before M3 is committed |
| **M3: Coverage and dynamic where-to-look** (plus minimal commit review if VA-8 passes) | WL-2, 3, 5; C1a/C1b/C4/C5 enabled; TQ-2, 3; EX-7; CL-4, 6; ID-7; IN-8; SW-4, 17, 18, 22, 23, 26, 31; SW-1b; SW-15's property-test markers; EX-10's dependency versions.<br>**If VA-9 passes:** NO-6; SW-16b (with CL-3's harness-literal clause).<br>**If VA-8 passes, minimal commit review:** IN-5; ID-8; CM-2–6, 9, 10, 12, 15, 16 (coverage half and not-run line), 18, 19, 20; EX-15. Until bisect (CM-1) ships in M4, a history above the sweep limit gets no commit review, and the header says so | Appendix A golden (the full v1.0 configuration) passes. WL-3 acceptance on a fixture run in SW-23's held-coverage mode. C5 scored against 20× reruns (SM-6). SM-7's TQ-6 lead-order contrast, pre-registered with the main study. If minimal commit review shipped: UC-5a (without its TDD-arc pattern) to UC-5c on fixtures; Appendix A.4 golden in its M3 variant, with the Structure label in its withheld form until SM-14 is read; SM-14 first reading; sweep cost against NFR-18 |
| **M4: Commit review** (the rest; or all of it, as a drill-down, if VA-8 failed) | If VA-8 passed: CM-1, 7, 8, 11, 14.<br>If VA-8 failed: IN-5; ID-8; CM-1–12, 14, 15, 16 (coverage half and not-run line), 18–20; EX-15, with the PR view always leading (CM-3's curated branch disabled) | UC-5a–d. Bisect and sweep cost against NFR-18. One conformance fixture per pattern. SM-14 first reading if CM-10 first ships here (VA-8 failed) |
| **M5: CI integration** | GitHub Action (sandboxed run, trusted poster; Linux first); IN-4; EX-16; FI-7, 8; NZ-3; RP-4's size limit and truncation; RP-7; NFR-2, 8–14; shared cache | Fork PRs with no secrets exposed (security review). Pilot repository ≥ 4 weeks with SM-10/11/12 |
| **M6: Sensitivity and candidates** | TK-13, 14; TQ-4 (full), TQ-7; SW-24, 32, 33; IN-7; EX-14; CM-16 (mutation half), CM-17. TK-13, TQ-4 and SW-33 move to M3 if VA-7 fails or M0 finds changed-line mutation cheap enough | Tool-generated evidence kept visibly separate. A/B reported as rows moved |
| **M7: More profiles** | SW-27 (Xcode), SW-6, the second language (OQ-9), the core check on Defects4J/BugSwarm/SWE-bench | The second profile passes conformance with frozen expected reports |

---

## 17. Open questions

| ID | Question | Notes |
|---|---|---|
| OQ-1 | Final method and instrument names; trademark and registry checks for them | §15.3. The product and the CLI are named (E150) |
| OQ-2 | Classification of a support target used by both tests and production | SW-10 default |
| OQ-3 | Rename threshold and algorithm | Tuning split |
| OQ-4 | Should signature stubbing ever turn N2/M10/M11 into real before-results, and how would it be labelled? | Revisit with M6 |
| OQ-5 | Can R00 come from main-branch CI history, and under which fingerprint guarantees? | EX-8 requires a rerun today |
| OQ-6 | Default snapshot conventions in Swift | Config-only in v1 |
| OQ-7 | Tag rows *related to the stated bug / adjacent / unrelated* through explicit issue links? | Explicit links only, never inference |
| OQ-8 | Should `--fail-on` exist at all? | Off by default; never cross-instrument (TK-10) |
| OQ-9 | Second profile: Python/pytest (cheap) or Java/JUnit (best ground truth)? | Decide at M6 |
| OQ-10 | The four-column table on narrow surfaces | M1 design |
| OQ-11 | Event-stream parity on Linux; how much stable versions lose compared with version 0 | M0 |
| OQ-12 | Is an unpinned-hashing arm worth its cost? | §12.6 |
| OQ-13 | Should hunk order use **any** cross-instrument signal? The current answer is no: ordering by evidence count is a combined score in disguise | TK-7 |
| OQ-14 | Which SwiftProjectLint rules are on by default, and who owns their measured precision? | SW-29, RK-14 |
| OQ-15 | Metrics-tool contract: symbol identity, which metrics, display thresholds. Drafted in `docs/metrics-provider-contract.md`; which program hosts it, and the threshold, are the owner's to settle | SW-30 |
| OQ-16 | Overlap between SwiftLint's complexity rule and the metrics tool: dedupe, or show both? | RK-15 |
| OQ-17 | Business model | NFR-27. The licence is MIT (E151) |
| OQ-18 | Base config by default (TK-3): does it make a PR that legitimately adds a rule too noisy? | Measure on the random arm |
| OQ-19 | Pin property-test seeds across arms through an upstream environment seed hook, or accept randomised rows as disclosed Indeterminate? Is an exploration pass, whose finds must then be replayed, worth its cost? | §12.6, VA-9, NO-6. Caveats:<br>• A pinned seed gives the same inputs only when the generator and everything it reads are identical. Generators derived from production types (a `CaseIterable` enum gaining a case, generators derived from a type's `init` (for example by SwiftPropertyLaws), a `.filter` that calls production code) draw differently on old and new code. Pinning would then turn sampling into **stable**, gate-passing disagreement, and possibly a false U2 "regression".<br>• Generators that call the system RNG directly bypass the seed.<br>• Replay must not go through `.fixedSeed`: it forces one trial, turns warnings into failures and records an issue on a pass.<br>• Value-level replay needs a serialisable counterexample upstream; today it is printed text.<br>• A trial that traps loses its seed.<br>Prior art: Hypothesis (Appendix B) |
| OQ-20 | Should S4 rows ("support discriminates") count in the FI-10 headline, and if so how? Proposed, not adopted: keep them out of k and out of TQ-1's discriminate set, and add a separate clause, "k of n tests change outcome between old and new code · j more only with this PR's support changes (S4)" | FI-10, TQ-1, S4, SM-1. Why S4 rows stay out of k for now:<br>• One S4 matrix fits two readings: support strengthened so that the test now tells old code from new, or a fixture written to fit the new behaviour (S1 seen from the other side). The headline is the line a reviewer trusts in order to read less (G-10), so counting an ambiguous row there flatters the PR in exactly the case that needs care.<br>• S4 is `note` until SM-1 measures it, and FI-10 is a P0 golden.<br>• TQ-1 counts new and modified tests; an S4 test's body is unchanged, so adding S4 rows to k without changing n mixes the two populations being counted.<br>Rule for moving S4 into k: SM-1 shows that strengthened support dominates S4 rows. Randomised rows are already excluded from S4 while seeds are unpinned (OQ-19) |

---

## Appendix A: Worked example (ILLUSTRATIVE, and conformance fixture `ledger-pr42`)

> **Everything here is invented to show the format.** The package, PR, tests, outcomes, lines and timings are fictional. The scenario shows the **full v1.0 configuration**: Tier 2, per-test coverage for flagged rows plus change coverage, with SW-23's held-coverage mode off (its default), and providers SwiftLint, SwiftProjectLint (architecture subset) and complexity. Every test in `ledger-pr42` is Swift Testing, so no rule is disabled for XCTest rows; the conformance kit's XCTest scenario covers that case (§11.4). A.1–A.3 show the PR view of a run without commit review; with commit review (A.4), CM-3 leads with it, and A.1's table and hunk view collapse to the headline (RP-3). The M1 variant of this fixture differs as follows:
>
> - **No coverage:** the header reads "coverage: none"; the change-coverage line, the TQ-3 line and the hunk view's coverage lines are dropped; C1a, C1b and C5 do not fire, so the note count is 1 and the FLAKY row carries no C5 annotation.
> - **`[static]` links replace `[coverage]` ones:** M2 links `Money.swift:12-19` `[static]`, and N3 `parsesCurrencyCode()` reads "no changed symbol referenced" and stays `note` (it would be `suspicious` if it linked a hunk no N1 row links to).
> - **Held wording is the same as v1.0's,** "held: 208; whether they execute the change: unknown", since neither collects held coverage.
> - **No providers and no EX-7:** the provider lines and the confirmation line are dropped, and the provenance says once that no flip is confirmed (E136).
> - **Test-quality block:** TQ-2 and TQ-3 are dropped; TQ-1 and the mutation not-run line stay.
> - **Header:** adds "rename matching: identical bodies only (SW-18 not built)" (ID-5).
> - **No commit review** (A.4).

**Scenario:** SwiftPM package `Ledger`, PR #42 *"Round negative amounts half away from zero"*.

| Commit | Message | What it does |
|---|---|---|
| c0 | `refactor: tidy total(of:) and its test` | Tidies `total(of:)` (fixing a long line) and renames a local in `MoneyTests/totalOfEmptyIsZero()`: a structural test edit (M1) |
| c1 | `test: add rounding tests` | Adds `roundsNegativeHalfAwayFromZero()` (red on old code) and `parsesCurrencyCode()` |
| c2 | `fix: rounding for negatives` | Changes `rounded()`. Drops `LegacyTests/testTruncatesNegative()`. Adds `ExchangeTests/convertsWithRate(rate:)` with a new API. Loosens the assertion in `totalOfEmptyIsZero()` |
| c3 | `refactor: tidy Money formatting` | Rewrites `formatAmount(_:)` and breaks `formatsZeroAmount()`. Simplifies `formatted(locale:)` |

### A.1 Terminal output (illustrative)

```text
3 of 215 tests change outcome between old and new code (2 suspicious · 1 expected).
3 suspicious · 4 note · 1 indeterminate · 1 uninformative · 1 expected · held: 208; whether they execute the change: unknown
Test quality: new/modified tests: 1 of 4 discriminate (N1) · 2 pass on old code too (N3, M2) · 1 no before-evidence (N2) · guarantees removed: 1 (X1r)
              3 of 4 execute a changed line (coverage shows execution, not checking) · assertion-free: 0 · mutation: not run (test strength on changed lines unknown)
Changed executable lines exercised: 37 of 52 (71%)
SwiftLint: +2 new, 1 fixed in changed hunks · SwiftProjectLint: +1 new in diff, +1 outside the diff · complexity: 2 functions up, 1 down
lead: 1 discriminating test (N1) · 2 flipped (X1r, U2): per-test table first

LEVEL          TEST                                         CLASS               R00   R01     R10     R11         FINDING                        WHERE TO LOOK
suspicious     LegacyTests/testTruncatesNegative()          Dropped             PASS  —       FAIL@A  —           X1r Replaced; confirm intent   Money.swift:41-58 [static] ↔ roundsNegativeHalfAwayFromZero()
suspicious     FormatterTests/formatsZeroAmount()           Unchanged           PASS  ·       ·       FAIL@A      U2 Regression                  Formatter.swift:88-95 [static]
suspicious     MoneyTests/totalOfEmptyIsZero()              Modified-assertive  PASS  PASS    PASS    PASS        M2 Possibly weakened (looser)  Money.swift:12-19 [coverage]
note           MoneyTests/parsesCurrencyCode()              New                 —     PASS    —       PASS        N3 Does not discriminate       executes no changed line [coverage]
note           (hunk) Money.swift:102-110                   —                   ·     ·       ·       ·           C1a Unexercised change         Money.swift:102-110
note           (hunk) Money.swift:12-19                     —                   ·     ·       ·       ·           C1b Exercised, no outcome changed  Money.swift:12-19
note           (hunk) Exchange.swift:1-30                   —                   ·     ·       ·       ·           C1b Exercised, no outcome changed  Exchange.swift:1-30
indeterminate  ClockTests/expiresAfterTimeout()             Unchanged           PASS  ·       ·       FLAKY(2/3)  R11 FLAKY(2/3) · C5 probable flake (executes no changed line)
uninformative  ExchangeTests/convertsWithRate(rate:)        New                 —     DNC     —       PASS        N2 New API covered             Exchange.swift:1-30 [static]
expected       MoneyTests/roundsNegativeHalfAwayFromZero()  New                 —     FAIL@A  —       PASS        N1 Demonstrates change         Money.swift:41-58 [static]
… 208 held rows collapsed (--all)

WHERE TO LOOK
Formatter.swift:88-95  formatAmount(_:)
  behavior          U2 FormatterTests/formatsZeroAmount()  PASS → FAIL@A (3/3)  [static]
  coverage          executed by 1 flagged test (U2) · held: 208; whether they execute the change: unknown
  metrics           formatAmount(_:)  cyclomatic 4 → 11 (+7) · cognitive 3 → 14 (+11)
  SwiftProjectLint  +1 new: Layer Dependency (Formatter.swift:90)
  SwiftLint         +1 new: force_unwrapping (Formatter.swift:93)
Money.swift:12-19  total(of:)
  behavior          M2 MoneyTests/totalOfEmptyIsZero() (assertion looser) · C1b executed, no outcome changed
  coverage          executed by 1 flagged test (M2) · held: 208; whether they execute the change: unknown
  SwiftLint         1 fixed: line_length (Money.swift:15)
Money.swift:41-58  rounded()
  behavior          X1r LegacyTests/testTruncatesNegative() PASS → FAIL@A · N1 roundsNegativeHalfAwayFromZero() FAIL@A → PASS
  coverage          executed by 2 flagged tests (X1r on base code, N1) · held: 208; whether they execute the change: unknown
  metrics           rounded()  cyclomatic 3 → 5 (+2)
Exchange.swift:1-30  convert(_:rate:)  (new function)
  behavior          N2 ExchangeTests/convertsWithRate(rate:)  DNC → PASS  [static] · C1b executed, no outcome changed (DNC → PASS is no change of outcome)
  coverage          executed by 1 flagged test (N2) · held: 208; whether they execute the change: unknown
  SwiftLint         +1 new: identifier_name (Exchange.swift:12)
Money.swift:102-110  formatted(locale:)
  behavior          C1a no test executes these lines
  metrics           formatted(locale:)  cyclomatic 6 → 4 (−2)
Outside the diff
  SwiftProjectLint  +1 new in an unchanged file: Sources/LedgerUI/BalanceView.swift:33 (cross-file rule; no cause named, so not linked to a hunk)

TD-Review 0.2.0 · profile swift-spm 0.2.0 · Swift 6.4 · Tier 2
base 3f1c2ab → head 7a44e10   (base = merge-base with main)
arms: R00 ok · R01 ok (1 unit DNC) · R10 ok · R11 ok
repair: R01 round 1 excluded ExchangeTests.swift (DNC(unit) 1) · round 2 built
repetition: once; flipped and decisive hybrid cells ×3 in fresh processes
            (a test failing 10% of runs passes 3/3 ~73% of the time; P→P on both sides is not rerun)
confirmation: 3 of 3 verdict-bearing flips confirmed by a serial run; 0 order-dependent
pinned: SWIFT_DETERMINISTIC_HASHING=1 (may mask Set/Dictionary order bugs) · TZ=UTC · LC_ALL=en_US_POSIX · AppleLocale=en_US_POSIX
        · fresh home per arm and rerun
providers: swiftlint (base config) ok · swiftprojectlint (base config, architecture subset) ok · complexity ok
coverage: per-test for 7 flagged rows · aggregate change coverage · held coverage not run (SW-23)
integrity: evidence holds against reward-hacking the suite, not against code attacking the harness
```

`FAIL@A` = failed at an assertion. `·` = not run in this arm. `—` = absent. `[static]` = linked through the symbols the test body references (WL-1); an assertion failure carries no production frame, so no row here links `[stack]`. The headline prints first and the provenance block last (RP-2).

### A.2 Markdown PR comment (illustrative excerpt)

```markdown
### TD-Review: PR #42
**3 of 215 tests change outcome between old and new code (2 suspicious · 1 expected).**
SUSPICIOUS 3 · NOTE 4 · INDETERMINATE 1 · UNINFORMATIVE 1 · EXPECTED 1 · HELD 208; whether they execute the change: unknown
Test quality: new/modified tests: 1 of 4 discriminate (N1) · 2 pass on old code too (N3, M2) · 1 no before-evidence (N2) · guarantees removed: 1 (X1r) · 3 of 4 execute a changed line (coverage shows execution, not checking) · assertion-free: 0 · mutation: not run (test strength on changed lines unknown)
37 of 52 changed executable lines exercised (71%).
SwiftLint +2 new / 1 fixed · SwiftProjectLint +1 in diff, +1 outside · complexity 2 up, 1 down
Lead: 1 discriminating test (N1) · 2 flipped (X1r, U2): findings table first

| Level | Test | Class | old code | new code | Finding | Where to look |
|---|---|---|---|---|---|---|
| SUSPICIOUS | `LegacyTests/testTruncatesNegative()` | Dropped | PASS | **FAIL@A** | **X1r Replaced; confirm intent** (replacement: `roundsNegativeHalfAwayFromZero()`) | `Money.swift:41-58` |
| SUSPICIOUS | `FormatterTests/formatsZeroAmount()` | Unchanged | PASS | **FAIL@A** | **U2 Regression** | `Formatter.swift:88-95` (cyclomatic 4 → 11; +1 Layer Dependency) |
| SUSPICIOUS | `MoneyTests/totalOfEmptyIsZero()` | Modified (looser) | PASS / PASS | PASS / PASS | **M2 Possibly weakened** | `Money.swift:12-19` |

<details><summary>X1r · Replaced; confirm intent: why flagged / why benign</summary>

**Why flagged:** the dropped test passes on base code and fails on the PR's code (R10).
Evidence: `#expect(Money(-2.5).rounded() == -2)` → actual `-3` at LegacyTests.swift:27.
**Why this might be benign:** `roundsNegativeHalfAwayFromZero()` (N1) covers the same hunk and is the likely replacement spec. Confirm that dropping truncation is intended and say so in the PR.
</details>

<details><summary>Note (4) · Indeterminate (1) · Uninformative (1) · Expected (1) · Held (208) · Where to look (5 hunks + 1 outside)</summary> … </details>

<sub>base 3f1c2ab → head 7a44e10 · Swift 6.4 · repetition once + ×3 on flips · deterministic hashing pinned · providers on base config · evidence does not hold against code attacking the harness · full JSON in artifacts</sub>
```

#### Begin Sample Markdown (copied from above)
### TD-Review: PR #42
**3 of 215 tests distinguish old code from new.**
SUSPICIOUS 3 · NOTE 2 · INDETERMINATE 1 · UNINFORMATIVE 1 · EXPECTED 1 · HELD 208 (41 execute changed lines)
Test quality: new/modified tests: 1 of 4 discriminate (N1) · 2 pass on old code too (N3, M2) · 1 no before-evidence (N2) · guarantees removed: 1 (X1r) · 3 of 4 execute a changed line (coverage shows execution, not checking) · assertion-free: 0 · mutation: not run (test strength on changed lines unknown)
37 of 52 changed executable lines exercised (71%).
SwiftLint +2 new / 1 fixed · SwiftProjectLint +1 in diff, +1 outside · complexity 2 up, 1 down

| Level      | Test                                 | Class             | old code    | new code    | Finding                                                                            | Where to look                                                    |
| ---------- | ------------------------------------ | ----------------- | ----------- | ----------- | ---------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| SUSPICIOUS | `LegacyTests/testTruncatesNegative`  | Dropped           | PASS        | **FAIL@A**  | **X1r Replaced; confirm intent** (replacement: `roundsNegativeHalfAwayFromZero()`) | `Money.swift:41-58`                                              |
| SUSPICIOUS | `FormatterTests/formatsZeroAmount()` | Unchanged         | PASS        | **FAIL@A**  | **U2 Regression**                                                                  | `Formatter.swift:88-95` (cyclomatic 4 → 11; +1 Layer Dependency) |
| SUSPICIOUS | `MoneyTests/totalOfEmptyIsZero()`    | Modified (looser) | PASS / PASS | PASS / PASS | **M2 Possibly weakened**                                                           | `Money.swift:12-19`                                              |

<details><summary>X1r · Replaced; confirm intent: why flagged / why benign</summary>

**Why flagged:** the dropped test passes on base code and fails on the PR's code (R10).
Evidence: `#expect(Money(-2.5).rounded() == -2)` → actual `-3` at LegacyTests.swift:27.
**Why this might be benign:** `roundsNegativeHalfAwayFromZero()` (N1) covers the same hunk and is the likely replacement spec. Confirm that dropping truncation is intended and say so in the PR.
</details>

<details><summary>Note (2) · Indeterminate (1) · Uninformative (1) · Expected (1) · Held (208) · Where to look (5 hunks + 1 outside)</summary> … </details>

<sub>base 3f1c2ab → head 7a44e10 · Swift 6.4 · repetition once + ×3 on flips · deterministic hashing pinned · providers on base config · evidence does not hold against code attacking the harness · full JSON in artifacts</sub>

#### End Sample Markdown

*The block above keeps the v0.5 rendering. The rules now render its headline as "3 of 215 tests change outcome between old and new code (2 suspicious · 1 expected)" (FI-10), NOTE 4 (C1b's two hunk rows) and "Note (4)" in the `<details>` summary, "HELD 208; whether they execute the change: unknown" (SW-23), a TQ-6 lead line, and `LegacyTests/testTruncatesNegative()` with its argument-label parentheses (SW-5), as in the rendered copy above.*

### A.3 Why the headline counts are what they are

| Count                                          | Rows                                                                                                 |
| ---------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| Change outcome: 3 (2 suspicious · 1 expected)  | `testTruncatesNegative()` (X1r, P→R on R00/R10), `formatsZeroAmount()` (U2, P→R on R00/R11), `roundsNegativeHalfAwayFromZero()` (N1, R→P on R01/R11). `totalOfEmptyIsZero()` (M2, P→P; P→P) and `convertsWithRate(rate:)` (N2, D→P) do not count (FI-10) |
| Suspicious: 3                                  | X1r, U2, M2                                                                                          |
| Note: 4                                        | N3 (`parsesCurrencyCode()` links to no changed hunk, so `note`), C1a (one hunk row), C1b (two hunk rows: `Money.swift:12-19` is executed and linked only to M2's P→P; `Exchange.swift:1-30` is executed and linked only to N2's D→P, which is no change of outcome) |
| Indeterminate 1 · Uninformative 1 · Expected 1 | FLAKY row · N2 · N1                                                                                  |
| Tests: 215                                     | 208 held + 7 test rows (C1a and C1b are hunk rows, not tests)                                        |
| Held: 208                                      | U1 rows. Held coverage did not run (SW-23), so whether they execute the change is unknown            |
| Flagged rows: 7                                | The 7 non-neutral test rows (§6.7), the rows the header's per-test coverage covers; every new or modified row is flagged here, so no other row is added (SW-23)                   |
| Test quality: 4 new/modified                   | N1 `roundsNegativeHalfAwayFromZero()` · N3 `parsesCurrencyCode()` and M2 `totalOfEmptyIsZero()` · N2 `convertsWithRate(rate:)`; `parsesCurrencyCode()` executes no changed line. The buckets sum to 4: discriminate 1 · pass on old code too 2 · no before-evidence 1, and the other buckets are 0 and not shown (TQ-1) |

### A.4 Commit review (illustrative, `--replay full`)

The PR-level output above is unchanged by c0: at PR level, `totalOfEmptyIsZero()` is still one Modified-assertive row (M2), since its body changed and its assertion is looser base → head.

The complexity and lint deltas in the Support column and the reading plan are CM-17's (P2, M6), shown beyond the v1.0 configuration. This golden assumes SM-14 cleared its bar. The M3 variant of this golden (minimal commit review, §16) also drops the timeline table and its patterns (CM-7, CM-8), and, until SM-14 is read, shows c0's label in its withheld form, "no outcome moved; test edits M1 only" with its support line, counted in the header as Structure "(label withheld)" (SM-14, NZ-4, CM-15).

```text
history: 4 commits · 4 buildable · 0 fixups folded · 0 reverts paired · 0 base-advance merges · Mixed 0 of 4 · Unlabelled 0 of 4
         labels measured 4 of 4 (--replay full, under sweep limit 15) · squash on merge: not configured
one kind by the matrix: 3 of 4 commits (Structure 1 · Behaviour 2; 0 Behaviour commits also carry unlinked hunks:
         tidying or untested behaviour, not distinguished) · Regression 1 (c3)
lead: history curated (4 buildable commits; 0 Mixed, Unlabelled or Behaviour with unlinked hunks; 4 of 4 labels measured):
      commit review first
markers present on 4 of 4 commits
```

| Test | base·c0·c1·c2·c3 | Pattern |
|---|---|---|
| `MoneyTests/totalOfEmptyIsZero()` | `P·P·P·P·P` | Edited at c0 (M1, structural) and at c2 (M2, looser) |
| `MoneyTests/roundsNegativeHalfAwayFromZero()` | `—·—·R·P·P` | TDD arc (tolerated) |
| `MoneyTests/parsesCurrencyCode()` | `—·—·P·P·P` | — |
| `ExchangeTests/convertsWithRate(rate:)` | `—·—·—·P·P` | — |
| `LegacyTests/testTruncatesNegative()` | `P·P·P·—·—` | Dropped at c2 (X1r in c2's window and at PR level) |
| `FormatterTests/formatsZeroAmount()` | `P·P·P·P·R` | Flip at c3 |

| Commit (judged against) | Signature | Label | Support (CM-16, CM-17) | Message check |
|---|---|---|---|---|
| c0 (base) `refactor: tidy total(of:) and its test` | modified-structural 1 (M1); no outcome moved in any arm; production diff in 1 hunk | **Structure: no outcome moved** (measured) | 4 of 4 changed executable lines exercised (coverage shows execution, not checking) · mutation: not run · complexity unchanged · SwiftLint 1 fixed (line_length) | ok |
| c1 (c0) `test: add rounding tests` | added 2; no existing test changed outcome; no production diff | **Behaviour** (Spec) (measured) | — | ok |
| c2 (c1) `fix: rounding for negatives` | R→P 1 (added at c1); dropped 1; added 1 (DNC → PASS); modified-assertive 1 (looser) | **Behaviour** (Behaviour change) (measured) | — | ok |
| c3 (c2) `refactor: tidy Money formatting` | P→R 1 in an unedited test; no test edits | **Regression** (measured) | complexity: `formatAmount(_:)` 4 → 11 (+7), `formatted(locale:)` 6 → 4 (−2) · SwiftLint +1 new (force_unwrapping) · SwiftProjectLint +1 new (Layer Dependency) | **mismatch: `refactor:` with a flip** |

**Reading plan** (CM-19):

```text
c0  Structure: no outcome moved (measured)      refactor: tidy total(of:) and its test   message ok
    check: no outcome moved; how far the tests reach the hunk
    Money.swift:12-19  total(of:)    M1 totalOfEmptyIsZero() P→P; P→P · 4 of 4 changed executable lines exercised (coverage shows execution, not checking)
                                     mutation: not run · complexity unchanged · SwiftLint 1 fixed: line_length (Money.swift:15)
c1  Behaviour (Spec) (measured)                  test: add rounding tests                 message ok
    check: which new tests are red on c0 code, and at what
    no production hunks · roundsNegativeHalfAwayFromZero() FAIL@A on c0 code · parsesCurrencyCode() PASS on c0 code
c2  Behaviour (Behaviour change) (measured)      fix: rounding for negatives              message ok
    check: which rows moved, and where
    Money.swift:41-58     rounded()           U3 roundsNegativeHalfAwayFromZero() R→P (added at c1) [static] · X1r testTruncatesNegative() dropped [static]
    Exchange.swift:1-30   convert(_:rate:)    N2 convertsWithRate(rate:) DNC → PASS [static]
    test edit, no hunk in this commit:        M2 totalOfEmptyIsZero() P→P; P→P (assertion looser)
c3  Regression (measured)                        refactor: tidy Money formatting          MISMATCH: refactor: with a flip
    check: which rows moved, and where
    Formatter.swift:88-95  formatAmount(_:)    U2 formatsZeroAmount() PASS → FAIL@A [static] · cyclomatic 4 → 11 (+7)
                                               SwiftLint +1 new: force_unwrapping · SwiftProjectLint +1 new: Layer Dependency
    Money.swift:102-110    formatted(locale:)  no moved outcome · C1a no test executes these lines · cyclomatic 6 → 4 (−2)
```

c0 is the structure step: no outcome moved, and its support line shows how far that claim reaches (every changed executable line in its hunk is exercised; mutation did not run). c2's X1r rests on §6.8: `roundsNegativeHalfAwayFromZero()` is Unchanged in c2's window, so its R→P reads U3, and because it was added earlier in the PR (c1) it satisfies X1r's replacement condition. Without that clause c2 would read X1, `most-suspicious`, on the commit its tests justify. c3 claims structure, and the matrix refutes it. Its second hunk shows why "no moved outcome" is not "structure": no test executes it.

### A.5 JSON fragment (illustrative)

```json
{
  "schema_version": "0.2",
  "header": {
    "base": {"sha": "3f1c2ab", "prod_tree": "9e0d…", "test_tree": "41aa…"},
    "head": {"sha": "7a44e10", "prod_tree": "c2b7…", "test_tree": "88f0…"},
    "profile": "swift-spm@0.2.0",
    "repetition": {"protocol": "once+flipped", "k": 3, "fresh_process": true},
    "arms": {"R00": "ok", "R01": "ok", "R10": "ok", "R11": "ok"},
    "coverage": {"per_test": "flagged_rows", "flagged_rows": 7, "change_coverage": true, "held_coverage": false},
    "providers": [
      {"id": "swiftlint", "config_source": "base", "status": "ok"},
      {"id": "swiftprojectlint", "config_source": "base", "rule_subset": "architecture", "status": "ok"},
      {"id": "complexity", "status": "ok"}
    ],
    "disabled_rules": [],
    "integrity_limit": "evidence holds against reward-hacking the suite, not against code attacking the harness"
  },
  "rows": [{
    "id": {"module": "LedgerTests", "suite": ["LegacyTests"], "name": "testTruncatesNegative()", "case": null},
    "class": "dropped",
    "randomised_inputs": false,
    "cells": {
      "R00": {"outcome": "PASS", "runs": "1/1", "provenance": "author"},
      "R10": {"outcome": "FAIL", "runs": "3/3", "site": "assertion", "provenance": "author",
              "evidence": {"location": "Tests/LedgerTests/LegacyTests.swift:27",
                           "message": "Expectation failed: Money(-2.5).rounded() == -2",
                           "details": ["Money(-2.5).rounded() == -2 → false", "Money(-2.5).rounded() → -3"]}}
    },
    "findings": [{
      "rule": "X1r", "level": "suspicious", "title": "Replaced; confirm intent",
      "why_flagged": "Dropped test passes on base code and fails on head code.",
      "why_benign": "A new N1 test covers the same hunk and is likely the replacement spec.",
      "links": [{"type": "replacement", "row": "LedgerTests/MoneyTests/roundsNegativeHalfAwayFromZero()"}],
      "where_to_look": [{"file": "Sources/Ledger/Money.swift", "lines": [41, 58], "link": "static"}]
    }]
  }],
  "hunks": [{
    "file": "Sources/Ledger/Formatter.swift", "lines": [88, 95], "symbol": "formatAmount(_:)",
    "evidence": [
      {"instrument": "behavior", "rule": "U2", "row": "LedgerTests/FormatterTests/formatsZeroAmount()", "provenance": "author"},
      {"instrument": "coverage", "executed_by_flagged": 1, "held_executing": "unknown"},
      {"instrument": "complexity", "kind": "metric", "metric_id": "cyclomatic", "before": 4, "after": 11, "delta": "increased"},
      {"instrument": "swiftprojectlint", "kind": "violation", "rule_id": "Layer Dependency", "delta": "new", "native_severity": "warning"},
      {"instrument": "swiftlint", "kind": "violation", "rule_id": "force_unwrapping", "delta": "new", "native_severity": "warning"}
    ]
  }]
}
```

---

## Appendix B: Adjacent work

| Prior art | What it does | How this product differs | What it borrows |
|---|---|---|---|
| SWE-bench F2P/P2P ([card](https://huggingface.co/datasets/princeton-nlp/SWE-bench_Verified/raw/refs%2Fpr%2F3/README.md)) | Labels tests before and after a gold patch, to grade agents | Covers R01/R11 only. No classes, no R10, no dropped-test run. Grading, not review | The vocabulary. Its weak-test problem is N3 |
| SWT-bench ([arXiv 2406.12952](https://arxiv.org/abs/2406.12952)) | Scores generated tests by F→P plus change coverage | A benchmark | Change coverage (WL-5) |
| Defects4J; BugSwarm ([arXiv 1903.06725](https://arxiv.org/abs/1903.06725)) | Bug/fix pairs | Datasets | Corpora (§13.3) |
| TestEvol (FSE 2012, [abstract](https://research.ibm.com/publications/understanding-myths-and-realities-of-test-suite-evolution)); DelTest (MSR 2025, [paper](https://hifromajay.github.io/papers/msr25.pdf)) | Test-suite evolution. Many add/delete pairs are renames. 24,431 deleted tests studied | Offline studies | Rename matching; dropped tests get their own rows. *TestEvol cross-version execution unverified* |
| Google mutation testing in review (TSE 2021, [paper](https://research.google/pubs/practical-mutation-testing-at-scale-a-view-from-google/)); cargo-mutants `--in-diff` ([docs](https://mutants.rs/pr-diff.html)); muter ([repo](https://github.com/muter-mutation-testing/muter)): last release 2023, and per SwiftMutator's README its `main` reports 0% for SwiftPM projects on current toolchains (muter#307); **SwiftMutator** ([repo](https://github.com/Joseph-Cursio/SwiftMutator)), the user's maintained fork of Muter, with changed-line mode, killing tests per mutant, and SARIF/JSON/Stryker reports; swift-mutation-testing ([repo](https://github.com/ericodx/swift-mutation-testing), [discussion](https://github.com/ericodx/swift-mutation-testing/discussions/55)), an independent, actively maintained alternative | Surviving mutants on changed lines, in review. Google: 24k+ developers, with noise caps | Synthetic faults | Precedent for execution evidence in review; **noise caps (NZ-2, TK-12)**; mutation provider (TK-13), Swift adapter SW-33 |
| DeFlaker (ICSE 2018, [paper](https://cs.cornell.edu/~legunsen/pubs/BellETAL18DeFlaker.pdf)) | A newly failing test that executed no changed code → flaky (reported 95.5% recall, 1.5% false alarms) | — | C5, as an annotation only |
| Test impact analysis ([Azure](https://learn.microsoft.com/en-us/vsts/build-release/test/test-impact-analysis), [Develocity](https://docs.gradle.com/develocity/predictive-test-selection), Launchable/[CloudBees](https://cloudbees.com/blog/cloudbees-acquires-launchable-to-enable-development-teams-to-iterate-faster)) | Skips tests to save time | Can hide U2 | Opt-in, disclosed selection (EX-14) |
| Patch coverage ([Codecov](https://docs.codecov.com/docs/coverage-percentages)) | Coverage of the diff's lines | Aggregate only | C1a/C1b |
| git-test ([repo](https://github.com/mhagger/git-test)); `git bisect` | Per-commit runs with a tree-keyed cache | Whole-suite pass/fail | Tree keys (IN-2); bisect for long histories (CM-1) |
| Zorro ([Springer](https://link.springer.com/chapter/10.1007/11754305_35)) | TDD episodes from IDE events (89% in a pilot) | IDE telemetry | Episode rules (CM-8/10) |
| Datadog Swift TIA ([docs](https://docs.datadoghq.com/tests/test_impact_analysis/setup/swift/)) | Per-test coverage for Swift | Selection | SW-24 |
| SARIF 2.1.0 `baselineState`, `partialFingerprints` | Standard fields for result deltas and matching | A format | TK-8/9 (background knowledge, unverified in research) |
| Spectrum-based fault localisation (Ochiai) | Ranks code by how strongly it is associated with failing tests | Debugging aid | WL-3 (background knowledge, unverified in research) |
| Delta debugging; Bazel caching; Gerrit Checks; stacked diffs | **Background knowledge, unverified** | — | Ablation (TK-13); delivery channels |
| Spadini et al., test-driven code review (ICSE 2019, DOI [10.1109/ICSE.2019.00110](https://doi.org/10.1109/ICSE.2019.00110), [local PDF](Spadini%20et%20al%202019.pdf)); test review in Gerrit (ICSE 2018, DOI [10.1145/3180155.3180192](https://doi.org/10.1145/3180155.3180192)); its replication on pull requests ([arXiv 2603.15935](https://arxiv.org/abs/2603.15935), [local PDF](Sun%20et%20al%20arXiv%202603.15935.pdf), preprint) | Reading tests first, in an experiment; how tests are reviewed | Studies of a reading practice. Nothing is executed | The method's lineage; barriers 2 and 4 (§2, item 4); the missing coverage information |
| Code coverage at Google (Ivanković et al., ESEC/FSE 2019, DOI [10.1145/3338906.3340459](https://doi.org/10.1145/3338906.3340459)) | Coverage for about 1 billion lines a day, shown in review | A practice report from one company. The authors cannot tell whether coverage improved quality | Support for the hypothesis (tooling and quantity); TQ-3's "execution, not checking" label |
| "Does Mutation Testing Improve Testing Practices?" (Petrović et al., ICSE 2021, [arXiv 2103.07189](https://arxiv.org/abs/2103.07189), [local PDF](Petrovic%20et%20al%202021.pdf)); ACH at Meta (Foster et al., FSE Companion 2025, [arXiv 2501.12862](https://arxiv.org/abs/2501.12862)) | Mutant exposure linked to more tests and fewer surviving mutants (observational, one company); mutation-guided LLM test generation, 73% of 571 tests accepted | Practice reports | The strongest support for the quality half of the hypothesis; TQ-4 |
| Bailey & Cadar (ICST 2025, [page](https://srg.doc.ic.ac.uk/publications/25-testing-evol-icst.html)) | Code, test and coverage evolution in 9 mature C/C++ projects | Trend data on quantity and coverage, not quality. Flaky share rose | VA-7's indicators; RK-2 |
| Inozemtseva & Holmes (ICSE 2014, DOI [10.1145/2568225.2568271](https://doi.org/10.1145/2568225.2568271)); Chen et al. (ASE 2020, DOI [10.1145/3324884.3416667](https://doi.org/10.1145/3324884.3416667); detailed results not verified) | Coverage vs suite effectiveness once size is controlled, and a method challenge | Studies | Coverage is a weak proxy (§7.11, RK-18) |
| Konstantinou et al. ([arXiv 2410.21136](https://arxiv.org/abs/2410.21136), preprint); Ouédraogo et al. ([arXiv 2410.10628](https://arxiv.org/abs/2410.10628), preprint); Panichella et al. (EMSE 2022, DOI [10.1007/s10664-022-10207-5](https://doi.org/10.1007/s10664-022-10207-5)) | LLM oracles assert current behaviour; test smells recur in LLM-generated tests; smell detectors misclassify more than 70% | Studies | RK-18; why TQ-2 avoids general smell catalogues |
| Stryker, PIT, cargo-mutants adoption trends | **[unverified]**: no citable trend data was found | — | Not cited as evidence for the hypothesis |
| Kent Beck: "Structure & Behavior" (9 Feb 2021, [post](https://newsletter.kentbeck.com/p/structure-and-behavior)) and "Structure & Behavior PRs" (11 Feb 2021, [post](https://newsletter.kentbeck.com/p/structure-and-behavior-prs)); *Tidy First?* (O'Reilly 2023, [book](https://www.oreilly.com/library/view/tidy-first/9781098151232/)), ch. 16 "Separate Tidying" and ch. 20 "Getting Untangled" (drafted as "Getting Untangled", 5 Apr 2022, [post](https://newsletter.kentbeck.com/p/getting-untangled)) | Structure changes are cheap to reverse, behaviour changes are not, so they deserve different scrutiny. "Constrain PRs to only contain one kind of change or the other", framed as a one-week experiment. A sequence of commits inside one PR is one acceptable way to untangle mixed work | A practice recommendation whose unit is the PR, framed as an experiment and an economic trade-off. Nothing checks it. The posts and the table of contents are verified; ch. 16's wording comes from secondary chapter notes **[not verified against the book]** | The two kinds of step (§6.8, CM-10), as background, not evidence that the practice pays off (§2, item 6). The commit-level check is TDR's inference, not Beck's proposal |
| Martin Fowler, the "two hats": *Refactoring* (1999; 2nd ed. 2018, ch. 2 "The Two Hats" per secondary sources); "Workflows of Refactoring" (martinfowler.com, 8 Jan 2014, verified) | Adding function or refactoring, one hat at a time, swapped as often as every few minutes | A working mode, not a rule about commits or version control. The book's wording, and its attribution of the metaphor to Beck, are **[unverified]** | The vocabulary of §6.8 |
| Linux kernel "Submitting patches" ("Separate each logical change into a separate patch", verified); Git's SubmittingPatches ("Make separate commits for logically separate changes", verified) | Per-patch separation of logical changes. The kernel requires every patch to build and run, because `git bisect` may stop at any point | Strict at commit level, with a mechanical reason, but about logical changes, not structure versus behaviour | The per-commit form of the norm (§2, item 6); buildable windows (CM-6) |
| Conventional Commits v1.0.0 ([spec](https://www.conventionalcommits.org/en/v1.0.0/)); Angular commit message guidelines | `refactor` is only a recommended type in Conventional Commits; Angular defines it as "A code change that neither fixes a bug nor adds a feature" | Labels, with no rule against mixing | CM-12's explicit markers |
| Murphy-Hill, Parnin & Black, "How We Refactor, and How We Know It" (ICSE 2009, [PDF](https://people.scs.carleton.ca/~jeanpier/Fall2021/Topic%204-%20About%20Smells%20and%20Refactoring/5-%20HowWeRefactor-icse09.pdf); extended in TSE 2012, figures not checked against it) | In Eclipse's history about 98% of refactorings sat in mixed commits, and about 3% of commits were pure refactoring. Commit messages were unreliable signs of refactoring | Mining study | Mixing is the norm (§2, item 6; RK-17); why labels come from the matrix, not the message |
| Herzig & Zeller (MSR 2013, [PDF](https://www.st.cs.uni-saarland.de/publications/files/herzig-msr-2013.pdf)); Tao & Kim (MSR 2015, [PDF](https://hunkim.cse.ust.hk/papers/tao-msr2015.pdf)) | Up to 15% of bug fixes tangled; up to 29% of changes composite, and partitioned changes easier to review in a small user study | Mining and user studies | §2, item 6 |
| di Biase, Bruntink, van Deursen & Bacchelli, "The effects of change decomposition on code review" (PeerJ CS 5:e193, 2019, [PMC](https://pmc.ncbi.nlm.nih.gov/articles/PMC7924728/)) | Controlled experiment, 28 participants: untangled changes gave fewer false positives, but no difference in defects found, understanding or review time | An experiment on decomposition, with no execution evidence | Why commit review claims less noisy reading, not faster review, and not more defects found (§2, item 6; §7.10); basis of G-10 and NG-8 |
| SmartBear / Cisco code review study ([SmartBear](https://smartbear.com/learn/code-review/best-practices-for-peer-code-review/)) | 2,500 reviews, 3.2M lines; recommends reviewing 200–400 lines over 60–90 minutes | Vendor material, not peer reviewed: practitioner guidance, not established fact | The illustrative large-PR threshold in SM-7's effort-exhaustion contrast |
| AlOmar et al. (ICSE-SEIP 2021, [arXiv 2102.05201](https://arxiv.org/abs/2102.05201); MSR 2022, [arXiv 2203.14404](https://arxiv.org/abs/2203.14404)); Brito & Valente, RAID (ICPC 2021, [arXiv 2103.11453](https://arxiv.org/abs/2103.11453)) | Refactoring-related reviews took more effort (OpenStack, 11,010 reviews); at Xerox (24 developers) their intent was harder to judge and they took longer to resolve; annotating detected refactorings cut median lines to review (14.5 → 2 for moves, 113 → 55 for extractions; 8 developers) | Studies and a refactoring-detection tool. RAID detects refactorings statically; it does not check that behaviour held | Motivation for per-commit labels (§2, item 6); §15.2 |
| Bavota et al., "When Does a Refactoring Induce Bugs?" (SCAM 2012, [PDF](https://people.lu.usi.ch/bavotg/papers/scam2012.pdf)); Di Penta, Bavota & Zampetti (ESEC/FSE 2020, [arXiv 2009.11685](https://arxiv.org/abs/2009.11685)), a replication on 103 systems | About 15% of 15,008 refactorings were likely followed by a bug fix, more for hierarchy refactorings | Mining studies | Why a Structure label carries its support (CM-16) and is not certification (RK-17) |
| Bock, Mockus & Vasilescu (ASE 2026, [arXiv 2608.03007](https://arxiv.org/abs/2608.03007)); Sun et al., "Recovering Revisions of Pull Requests with Altered History" (ASE 2026, [PDF](https://rebels.cs.uwaterloo.ca/papers/ase2026_sun.pdf), [local PDF](Sun%20et%20al%20ASE%202026.pdf); venue from the authors' lab page) | 39% of public GitHub projects with more than 1,000 commits have at least one squash-merged commit, up from 18% in 2016 (a lower bound), and in 8 large projects 35–65% of merged PRs had more than one commit; about 26% of 935,011 PRs were force-pushed | Mining studies | Commit review reads the PR branch before merge (CM-20); VA-8 reads commits from the host |
| Barnett et al., ClusterChanges (ICSE 2015, [page](https://www.microsoft.com/en-us/research/publication/helping-developers-help-themselves-automatic-decomposition-of-code-review-changesets/)); Shen et al., SmartCommit (ESEC/FSE 2021, [page](https://2021.esec-fse.org/details/fse-2021-papers/20/SmartCommit-A-Graph-Based-Interactive-Assistant-for-Activity-Oriented-Commits)); Jiang et al., "Runnable Commit Untangling for Coding Agents" ([arXiv 2610.11593](https://arxiv.org/abs/2610.11593), preprint) | Automatic decomposition of a change into parts. Four baseline untangling methods left 20.6–37.4% of the resulting histories unrunnable | Tools that split a change. TDR reads the history the author wrote and never splits it (CM-20) | Not borrowed: a split history must build at every commit for the matrix to run, so automatic splitting stays out of scope |
| Hypothesis, Python property-based testing ([API reference](https://hypothesis.readthedocs.io/en/latest/reference/api.html)) | `derandomize` seeds from a hash of the test function, and its CI profile turns it on. Failing examples are saved to an example database and replayed first. `--hypothesis-seed` sets a seed from the command line without editing source; `@seed` sets one in source. `FlakyFailure` is raised when a value failed once and a re-run passed or failed differently | A property-testing library, not a review tool. swift-property-based has none of these: no command-line or environment seed, no derandomize, no failure database | The options in OQ-19, as prior art. `FlakyFailure` is the closest practitioner precedent for a sampled failure a re-run did not repeat (NO-6) |
| OSS-Fuzz CIFuzz ([docs](https://google.github.io/oss-fuzz/getting-started/continuous-integration/)); ClusterFuzzLite ([site](https://google.github.io/clusterfuzzlite/), [GitHub Actions](https://google.github.io/clusterfuzzlite/running-clusterfuzzlite/github-actions/)) | Short fuzz campaigns on a pull request (CIFuzz: 600 s by default; ClusterFuzzLite: `mode: 'code-change'`). A crash is reported only if it reproduces on the PR build and not on base builds. The crashing input is uploaded, and both can emit SARIF. ClusterFuzzLite lists Swift as supported; whether CIFuzz accepts Swift is not stated **[U]** | Fuzzing, which stays outside TDR's v1 matrix (NG-3). The output is a crash with a reproducer file, not a per-test verdict | Precedent for base-versus-head novelty, the same old-versus-new idea as R00/R11 (§15.2). Committed reproducers enter TDR as ordinary tests |

---

## Revision notes (v1.0, amended 2027-01-01)

- **The product is called TD-Review and its command `td-review` (owner decision; E150 in `docs/execution-decisions.md`).** "Review Evidence" and `revid` were placeholders. §15.3, OQ-1, the header and Appendix A's samples follow. No requirement, rule or outcome changes.
- **The licence is MIT (owner decision; E151).** OQ-17 keeps the business model.

## Revision notes (v1.0, amended 2026-12-31)

- **A known issue that happens reads as a pass (#72; E127 in `docs/execution-decisions.md`).** `XFAIL` gated almost every rule, so a regression in a test with a known issue was only Indeterminate, and so was every unedited test that has one. §6.5 now lets `XFAIL` match `P` where the row passes nowhere without its known issue, and FI-10 counts it so. §7.7 gains U10, N6 and N7. A known issue that wasn't seen on the old code can be the pull request's own bug, so it never gives a verdict milder than `verify`, and such a test replaces no dropped one (X1r). N5 is left with skipped tests; U7's text says that the test fails. The levels were chosen by reading, not measured (SM-1).

## Revision notes (v1.0, amended 2026-12-29)

- **NFR-15's limit goes from 3× to a median of at most 4× and a p90 of at most 6× (owner decision).** It was raised **after the result was known:** on tuning-1, plain Tier 2 took a median 3.18× and a p90 of 5.07× a cold head build + test (n = 26), so the 3× limit was missed (`docs/m0-measurements.md`). The owner gave no number, only that 3× does not matter to them; these two figures were proposed and are what M0's exit reads as "NFR-15 revised".
  - **Coverage, which is inside NFR-15's budget, fits only if it is instrumented in place.** No TD-Review build collects it yet. Estimated from `docs/m0-measurements.md` (#16), not measured: in place it adds about 0.1× on the median PR. SW-22's separate instrumented build, as written, adds about 1.9×, which would put the median near 5× and the p90 near 7×, past both limits. So either SW-22 changes or this limit is reopened when coverage ships.
  - **The p90 is not settled for the population:** resampling the 26 repositories gives 3.99–7.21×, which holds 6×.
  - **VA-2's kill criterion is unchanged:** a median above 5×.
- **NFR-10 names the macOS isolation mechanism:** one throwaway macOS VM per run, with no network connected. M0 tried it beside Seatbelt profiles and a separate account, and priced it. "CI mode is Linux-only until then" is replaced by M5's own order, Linux first, and by the two questions M5 must settle: fetching dependencies, and keeping TD-Review apart from the tests. RK-11 follows.

## Revision notes (v1.0, amended 2026-12-26)

- **VA-7 loses its test-change threshold (owner decision).** VA-7 said "> 50% of PRs in the corpus have no test change" → reposition. **It was dropped after the result was known:** M0's tuning draw measured 68.7% (92 of 134 drawn PRs), above the threshold. The share is still reported, now also over source-changing PRs (`docs/m0-measurements.md`). The reasons:
  - TQ-6 already decides the lead for each PR: with no discriminating test and no changed outcome, the hunk view leads. A corpus-wide share adds little to that.
  - The share is a weak proxy. A PR with no test change can still move the outcome of an existing test. The drawn PRs also include many that change no package source, and packages with no SwiftPM test target.
  - It was to be read before M1 started (§16), and M1's code is now largely built.
  - Later tests are more direct: SM-1 (VA-3), VA-6 and SM-7 (VA-10).
- **What stays:** VA-7's other threshold (< 25% of new and modified tests discriminate), still *illustrative* and unmeasured. VA-7 can now fail only on it, so the reposition and VA-7's part in the TK-13 pull-forward (§7.11, §16) wait for that share. M0's cost route to the pull-forward is unchanged.
- **M0's desk items are written.** The conformance spec (§11.4) and the metrics-tool contract (OQ-15) are drafts in `docs/`. SW-28's **[U]** is answered: SwiftLint has a SARIF reporter, and JSON stays the input. The doc-lint checks quoted acceptance strings against Appendix A, and the acceptance cells of CM-12 and UC-5a now name A.4, which prints their strings. No requirement changes.

## Revision notes (v0.6 → v1.0)

- **v0.6 is relabelled v1.0 with no change to any requirement, rule or golden.** The owner confirmed every v0.6 owner decision as drafted (listed under v0.5 → v0.6). The header, the Owner line and §16's note on milestone owners are updated.
- **Still open at v1.0:** the owner, milestone owners and dates (set at M0 exit), OQ-1 to OQ-20, and every threshold marked *illustrative*, which M0 exit fixes (§5).
- **Moved:** the PRD, its earlier versions, the v0.5 review and the four local PDFs it links now live together in `TestDrivenReview_Swift`, so every relative link still resolves.

## Revision notes (v0.5 → v0.6)

- **G-10 now has a decision rule** (new VA-10, §16, SM-7). The pre-registered SM-7 study moves from "after M5" to its own row directly after M2, before M3 is committed, with C vs B as the primary contrast and the effort-exhaustion contrast beside it. VA-10 takes SM-7's effect size and margin, fixed at M0 exit; a null result stops investment past M2 and repositions the product around the toolkit join and the hunk view (as VA-4), and an inconclusive one needs a recorded owner decision before M3. The instrumented review viewer is M2 scope. M1's optional effort probe (arm A against A plus the matrix) is a directional signal only. The TQ-6 lead-order contrast stays at M3.
- **§1's effort lever rests on evidence the tool produces.** "Fewer lines to read closely" now means hunks the linked matrix evidence ranks low (TK-7; WL-3 only when held coverage ran) and Structure steps whose CM-16 line shows coverage or mutation, never a C1b hunk. §16 states which G-10 lever each milestone delivers; M1 claims only less reconstruction of what moved.
- **"Equal quality" means defects found** (G-10, NG-8, SM-7, RK-19, §13.1). Maintainability issues are a secondary C-vs-B outcome, reported, not gated. SM-7's effort outcomes follow a gatekeeping order (false-alarm comments, then time to complete the review), each read as a reduction, a null or inconclusive; "lines read closely" is a mechanism measure; non-inferiority holds only when the one-sided CI excludes the margin, and a crossing CI reads "inconclusive, G-10 not shown". Pre-registration states effect size, margin, n, unit and model. Whoever seeds defects is independent of the tool authors, under a taxonomy committed before any run that includes defects no test catches.
- **The evaluation split is defined, and each draw is opened once** (§13.3, NFR-26, VA-7/8/9, §13.1, §13.4, SM-1, SM-9, SM-14). The random-sample arm splits by repository with a committed seed. The tuning split serves calibration, NFR-26's A/B, the VA-7/8/9 profiles and M0's firing-rate estimates, and its figures are never reported as precision. Each milestone reading of SM-1, SM-9 or SM-14 draws a fresh evaluation sample, disjoint from earlier draws; each draw's PR list and key are committed before its first run, draws are disjoint by repository from the tuning split and by PR from each other, and M0 checks that the pool covers them. VA-8's tuning-split marks are never SM-14's reference.
- **Rare rules are sized for, and VA-3 tells unmeasured from failed** (§13.3, SM-1, VA-3, P3, M0). M0 bounds each suspicious-or-above rule's firing rate from static class frequencies, the M1 tool re-estimates it on the tuning split, and N is sized to it, stratifying and reweighting where that N cannot be labelled. VA-3 counts measured rules only, and an all-unmeasured result ships those rules at `note` with disclosure and enlarges the next draw. P3 finds them by rule ID at whatever level they ship.
- **Validation details:** VA-5 trips on a low acted-on rate alone, counts unanswered items as no action and defines scaling as rollout past the pilot repository; VA-6 has an illustrative 8-week timebox from M1 exit and a named action, and M2 is committed only once VA-6 is assessed; M0 exit fixes every §5 criterion as a numeric bound with a minimum n; SM-14 is read where CM-10 ships; M0's VA-7 discrimination share comes from a throwaway classifier on a hand-adjudicated subsample, after the static git screens; TK-13 and M0's exit now match §7.11 on the pull-forward.
- **FI-10's headline has a membership rule and a new noun** (FI-10, UC-2, RP-2, OQ-20). It reads "k of n tests change outcome between old and new code", with k by level. A row counts when its determinate outcome differs between its old-code and new-code cells, P against R, on the cells §7.7 reads for its class; a Modified row counts once if either version differs, so M4 counts; U5, `D`, declared, non-behavioural and gated cells never count, and S4 stays out (OQ-20). The phrase is distinct from TQ-1's "discriminate".
- **Held coverage is a priced, opt-in mode** (SW-23, FI-10, TK-7, WL-3, NFR-15, VA-2, RP-1, §6.7, RK-5, SW-31). The default collects per-test coverage for flagged rows and for new or modified rows only, so held reads "held: n; whether they execute the change: unknown", and WL-3 does not run, leaving hunks in TK-7's order. SW-23's held-coverage mode is priced at M0 apart from NFR-15's budget. §6.7 defines a flagged row once, and RP-1's header states the coverage collected.
- **Test-quality counting:** TQ-6 is P0 in M1, follows FI-10's membership (a discriminating new or modified test, or a row in k; so X2, and X4 when R→R, no longer qualify) and has an X2 refactor fixture; RP-3 follows it. TQ-1 gains "loosened to pass" (M4) and "edited while red on base" (M6, M7) buckets, counts M8 and unbucketed rows as Indeterminate, and sums to n; VA-7 reads those buckets. TQ-1 gains an acceptance clause for the sampled wording, and A.5 a `randomised_inputs` field.
- **Smaller counting and reporting fixes:** §12.10 discloses each limitation where it applies, with a "Shown when" column; the terminal prints the headline first and the provenance block last (RP-2); C1b joins M1's disabled list, and §11.2 keys C1a and C1b to aggregate coverage; NFR-2 compares determinate cells only, and §11.4 scripts fixture flakes; N4 and M9 read R11 only; §11.2 names S4 as the one rule `randomised_inputs` disables; M1 matches renamed tests on identical bodies only until SW-18 and discloses it (ID-5); RP-4's size limit and truncation move to M5 as P1, and NZ-2 caps the terminal at 50 non-neutral rows (*illustrative*); when commit review leads, the PR-level table and hunk view collapse to the headline.
- **Hybrid arms swap what §6.6 says they swap** (§6.6, SW-8, SW-9, §12.10, §13.3). SW-10 test-support targets under Sources/ are swapped with the test directories. SW-9 diffs each test and test-support target's declared fields (`dump-package`, and inherited package-level fields; the discovered file list is not compared, since the swap carries it, so a new test file still fires N1), and any difference makes that target's R01 and R10 cells, and its dependents', HARNESS-INCOMPATIBLE; v1 never splices manifests. Planted fixtures cover a support-only change, a declaration-only change and a new test file. §12.10 discloses that an inherited-field change gates every hybrid cell, and M0 and SM-5 measure how often.
- **The precision corpus's buildability is measured** (M0, VA-7, SM-13, §13.3, EX-10). M0 publishes the share of drawn PRs whose base and head both build, by cause; unbuildable PRs stay in every denominator as an exclusion count, and VA-7 and SM-13 report over drawn and over buildable PRs. EX-10 resolves a revision with no lock file under a date cutoff (merge date in the corpus, run date live), recorded in the header; the cutoff is P0 in M1, so M1's backtest builds the corpus as M0 did; the mechanism is **[U]**.
- **Swift corrections:** SW-1's note no longer calls `try #require` unaffected: a bare `try`, `#expect(try f() == x)` and `try #require(try f())` all read PASS when `f` throws **[V: 2.0.1, Swift 6.4.1]**, and §12.10 and §13.3's fixture (three variants and a control) follow. §12.6 pins `AppleLocale` on macOS and gives every arm and rerun a fresh home; NFR-5 never overlaps two arms' test runs on one machine. TQ-7 cites SwiftMutator's 20-test cap and `isComplete` flag **[V: its source]** and counts incomplete mutants apart. WL-2 diffs coverage only between pure arms, and SM-8 prices instrumented hybrid builds and held coverage separately.
- **Commit review no longer accuses a test-first history** (§6.8, X1r, CM-11, A.4). A test added earlier in the PR is never New in later windows (Unchanged unless edited again), so its R→P reads U3, annotated with the commit that added it; for X1r's replacement condition only, its R@A→P counts as an N1 row would. A.4's c2 now derives X1r (not X1) and prints the R→P as U3, and CM-11 adds a c1/c2 split fixture.
- **`[stack]` linkage only where a production frame can exist** (WL-1, UC-1, SW-3, §11.2, CM-15, M0). An assertion failure has no production frame, so every such red cell links `[static]`; `[stack]` stays for ERROR and CRASH cells whose frames include production code. SW-3 declares `stack_frames = false` for XCTest under SwiftPM, and the M0 probe records whether a Swift 6.4 issue event carries any backtrace.
- **Appendix A is re-derived from the current rules.** A.1 prints the headline first and the provenance last, with the new headline, held wording, 7 flagged rows and the coverage collected, a TQ-6 lead line, EX-4's repair rounds, EX-7's confirmation, the `AppleLocale` and fresh-home pins, `[static]` links and TK-7's hunk order. C1b now fires on two hunks (its condition says a D→P is no change of outcome, read per hunk), is titled "Exercised, no outcome changed", and both C1b hunks carry a coverage line, so the note count is 4. CM-15 defines a moved row (any row a CM-10 label rests on, N2 included) apart from FI-10's change of outcome. Every test in the fixture is Swift Testing, so the `disabled:` line and A.5's disabled rule are gone, `testTruncatesNegative()` carries its parentheses (SW-5), and §11.4 gains an XCTest scenario. A.3 explains each count; A.4 adds the reverts field and uses CM-16's aggregate coverage form; A.5 adds the coverage header, gives `testTruncatesNegative` its Swift Testing message and drops the stack. The intro lists the M1 variant's differences. The acceptance strings in TQ-3 and CM-12 quote the golden verbatim, TK-7's names its hunk's instrument lines, and M0's doc-lint checks each quoted string against its golden. The "Begin/End Sample Markdown" block is untouched; a note after it says what the rules now render differently.
- **New IDs:** VA-10. No ID was renumbered or removed.
- **Owner decisions** (drafted provisionally, then confirmed by the owner as drafted on 2026-11-24; each alternative is kept for the record):
  - Each milestone reading of SM-1, SM-9 or SM-14 draws a fresh evaluation sample (alternative: one final split opened once before the SM-7 study, with M1–M4 readings labelled as tuning figures).
  - N is sized to M0's firing-rate estimates, stratifying only where needed, and an all-unmeasured result does not gate M2 (alternative: always stratify, or gate M2 until one suspicious rule is measured).
  - VA-10's null action stops investment past M2; an inconclusive result needs a recorded decision before M3; the viewer is M2 scope (alternative: viewer in M1 so the M1 probe logs lines read, or let an inconclusive SM-7 proceed).
  - "Equal quality" means defects only (alternative: add maintainability issues to the non-inferiority check).
  - SM-7's gatekeeping order puts false-alarm comments first, as di Biase et al. 2019 suggests, then review time, so VA-10's null reads the outcome §1's evidence supports and §1's "measured, not promised" stands (alternatives: review time first, with §1 rewritten to make faster review the primary claim; or both co-primary under a Holm correction).
  - VA-6 has an 8-week timebox from M1 exit, M2 is committed only once VA-6 is assessed, and failure holds M2 until the beachhead is re-chosen (alternative: another timebox, re-choose in parallel with M2, or commit M2 at M1 exit and let a failed VA-6 stop it later).
  - Held coverage is an opt-in mode priced at M0, and without it WL-3 does not run (alternatives: held coverage by default, a bounded statically linked set, or Ochiai over flagged rows only).
  - k compares P against R on each class's cells; U5 does not count, and Support-affected rows read only the code effect (alternative: count red-kind changes, or read all four cells, which would put S4 in k before OQ-20 is decided).
  - The headline phrase is renamed to "change outcome between old and new code" (alternative: keep "distinguish old code from new" and add only the by-level breakdown).
  - TQ-6 ships in M1, and its SM-7 contrast stays at M3 (alternative: move the contrast into the post-M2 study).
  - M1 matches renamed tests on identical bodies only (alternative: SW-18 in M1 with a provisional threshold).
  - RP-4's size limit and truncation are P1 at M5, with a 50-row terminal cap (alternative: keep them P0 in M1, or no terminal cap).
  - M6 and M7 share an "edited while red on base" bucket (alternative: M7 under discriminate, M6 under red or silenced).
  - Any declaration difference makes the hybrid cells HARNESS-INCOMPATIBLE, read from `dump-package`'s declared fields, never `describe`'s discovered file list (alternative: splice manifests, or diff `describe` alone).
  - An inherited package-level field change keeps the full gate on every test target, disclosed in §12.10 and measured at M0 and in SM-5 (alternative: such rows' U-rules read R00 → R11, each pure arm with its own declaration, labelled `declaration-confounded`).
  - Corpus repositories with no `Package.resolved` resolve under a date cutoff, and VA-7's thresholds are unchanged (alternative: bound the draw window, or void VA-7 above an exclusion share).
  - WL-2 uses pure-arm coverage until M0 prices instrumented hybrid builds (alternative: build them from M3 within NFR-15).
  - Two arms' test runs never overlap on one machine; the Keychain redirect is **[U]** (alternative: concurrent runs with per-arm ports and paths).
  - `AppleLocale` is pinned on macOS through a launch argument or the per-arm home (alternative: keep `LC_ALL` only and disclose).
  - An R@A→P on a test added earlier in the PR satisfies X1r's replacement condition (alternative: read such a test as New against the PR base in later windows, which needs a base-code arm the window does not run and conflicts with §6.8).
  - `[stack]` is kept for ERROR and CRASH cells with production frames, and Swift Testing's `stack_frames` waits on the M0 probe (alternative: declare it false for Swift Testing now).
  - The `ledger-pr42` fixture runs the default coverage mode, so its goldens show the unknown held wording and TK-7's hunk order (alternative: run SW-23's held-coverage mode, which keeps "208 held (41 …)" but runs WL-3, which now orders hunks only within each TK-7 level).
  - For C1b, a D→P is no change of outcome, so C1b fires on `Exchange.swift:1-30` too (alternative: count D→P as moved, giving one C1b row and a note count of 3). CM-15's "moved row" is a second, defined term that includes N2, so A.4's headers stand.
  - Every test in `ledger-pr42` is Swift Testing; XCTest's disabled rules and "passed-or-skipped" held form move to a separate kit scenario (alternative: keep XCTest rows among the 208 held, state their count, and print the combined held form in A.1 and A.2).
  - CM-16's support line and A.4 use WL-5's aggregate form, because a Structure window has no flagged row (alternative: keep a per-test count and make CM-16 need held coverage).
  - The M1 variant is described as a list in the Appendix A intro (alternative: commit the M1 golden as a file at M0).

## Revision notes (v0.4 → v0.5)

- **Randomised inputs are disclosed** (§12.6, §11.2, §12.10). Property-test seeds cannot be pinned without a source edit in Swift today: swift-property-based draws a fresh seed for every trial, offers no environment or command-line seed, and its `.fixedSeed` is a source edit that runs one trial, so TDR never injects it. §12.6 gains a property-test RNG row and adds the property-test RNG and `.random(...)` to the known flake sources. A new static row flag, `randomised_inputs`, disables nothing and feeds the labels below. The determinacy gate and the outcome taxonomy are unchanged.
- **New NO-6 (P1): honest cause labels on randomised rows.** `FLAKY(k/n; sampled)` (still Indeterminate), `not reproduced (inputs redrawn)` instead of `order-dependent` (EX-7), an input-dependent why_benign on CR1, and no C5 "Probable flake". CL-8 now reads only determinate cells, and SM-6 reports sampled and environmental nondeterminism separately. SW-20 notes, as an M0 reading, that a failing property's uncapped shrink loop can read TIMEOUT. CF-2 notes that listing a property as known-flaky demotes its real counterexamples too.
- **Wording, not rules:** TQ-1 reads "no counterexample in n trials" for sampled rows and shows the trial budget once; N3's why_benign adds a generator that did not reach the failing region; TQ-4/TQ-7 label a kill by a randomised test `sampled-kill (n trials)`, still counted as a kill; FI-9 adds "property holds", "verified property", "proven", "crash-free" and "no crashes".
- **Harness literals are classified** (CL-3, new SW-16b). Trial count or budget, generator domain, filters and constant generators are never structural. A raise is `stricter` (M2s), so it no longer fires M2; a cut is `budget-reduced` and a narrowing `looser (domain)`, both read by M2; widening stays input. SW-15 adds `count: 0` and new SwiftPropertyLaws `suppressions:` as silence markers, TQ-2 adds `fixed-seed-committed`, and §2 item 5 and RK-10 list the moves.
- **M0 measures before more is built** (new VA-9; §16 M0; §13.3). It counts PRs that touch randomised rows, the distribution of detection probability q on old code, the rerun cost, PRs that add a property-test library as a new test-only dependency (no discrimination evidence under SW-9, now in §12.10), and, optionally, repositories with fuzz targets. NO-6 and SW-16b are built only if VA-9 shows a population. Ravi & Coblenz's finding is cited only as a hypothesis **[U]**. New planted property-test fixtures falsify the handling.
- **New OQ-19:** pin seeds across arms through an upstream hook, or accept randomised rows as disclosed Indeterminate? It lists why a pinned seed is not enough when generators derive from production types, and why replay cannot go through `.fixedSeed`. Appendix B adds Hypothesis.
- **New OQ-20:** should S4 rows count in the FI-10 headline? The proposal, a separate "only with this PR's support changes" clause kept out of k and TQ-1, is recorded but not adopted, along with the rule for moving S4 into k once SM-1 has measured it.
- **The throw swallow is disclosed** (SW-1 note, §12.10). swift-property-based 1.0.0 through 2.0.1 on Swift 6.2+ drops an error thrown from a property body, so such a property reads PASS until it is fixed upstream.
- **Fuzzing stays out of the matrix.** NG-3 says fuzz campaigns are tool-generated search outside v1, and committed reproducers and corpus-replay tests are ordinary tests. §15.2 and Appendix B add CIFuzz and ClusterFuzzLite as prior art for head-not-base crash reporting.
- **Gaps closed along the way:** `candidate` joins §6.2 and §8.2, with a head-versus-base delta matched through TK-4 and read by no rule, and TK-14 is reworded. New note-level S4, "support discriminates", applies to determinate rows only, is excluded on randomised rows while seeds are unpinned, and stays `note` until SM-1 measures it. EX-10 records resolved dependency versions per arm and discloses a test-only dependency that differs between compared cells, without making it part of the fingerprint.

## Revision notes (v0.3.1 → v0.4)

- **Commit mode is now commit review, a first-class view beside the PR view** (§7.10, reading guide, IN-5, §11, Appendix A.4). It restores the original idea: read a curated PR commit by commit, each commit a structure step or a behaviour step (new §6.8). CM-3's "the PR-level matrix always comes first" is replaced by an evidence-driven lead order like TQ-6: the PR view leads unless the history is curated, and the report prints the deciding condition.
- **The motivation now carries Beck's distinction, with the attribution corrected** (§2 item 6, G-6, Appendix B). Beck's documented unit is the PR; a commit sequence is one acceptable form of untangling; the two hats (Fowler) are a working mode; the strict per-commit norm is the kernel's. It is cited as background, not as evidence. The empirical record is stated plainly: mixing is the norm (Murphy-Hill et al.), and decomposition reduced false positives without finding more defects (di Biase et al.). So the claim is less noisy reading, not faster review. The matrix can **check** the split: a structure step moves no outcome, a behaviour step moves one.
- **CM-10's labels follow the two kinds of step (§6.8).** *Structure* replaces *Refactor* and admits M1 test edits. *Behaviour* groups Spec, Fix, a new *Feature* sub-label (production diff plus a new N1 test, or an N2 test shown as having no before-evidence) and Behaviour change. *Mixed* now means Regression together with Behaviour evidence, the only combination the labels allow; a tidying tangled into a behaviour commit is not Mixed, and shows up as that commit's "no moved outcome" hunks (CM-15), which CM-3's curated condition counts. *Unlabelled* is the new fallback, and an API-forced rename (M8) lands there by design.
- **New CM-15 to CM-20:** the one-kind hunk split and "one kind by the matrix: k of n commits" (CM-15); the support line behind every Structure claim, with "Structure (unexercised)" when C1a fires and a not-run disclosure (CM-16); per-commit metric and lint deltas (CM-17, P2); `measured` / `inferred` labels and the sweep, which for a commit whose test tree is unchanged is the full matrix at Tier 0 cost (CM-18); the per-commit reading plan (CM-19); and the history-shape header, which says when a history is not reviewable commit by commit (CM-20).
- **CM-1's bisect now serves long histories only**, with inferred labels disclosed. CM-12 adds the converse check (`feat:` / `fix:` with no discriminating row, at `note`). CM-9's signature counts structural test edits. NFR-18 and NFR-20 carry the per-commit costs, and CF-1 gains `commit_review:`.
- **Personas and use cases:** P1 and P2 use commit review, and P4 is narrowed to audit. UC-5 is split into UC-5a–d: tidy-then-change, Mixed, Structure (unexercised), and the transient regression bisect cannot see.
- **Validation:** new VA-8 (the share of curated PRs, from PR-branch commits, and the per-commit cost), whose kill criterion keeps commit review an M4 drill-down. New SM-14 measures Structure-label precision against blind labellers, per SM-13 stratum, and withholds the word below its bar. RK-17 adds the risk of a Structure label read as certification.
- **Roadmap:** M0 takes VA-8's profile. A minimal commit review moves to M3 if VA-8 passes; otherwise commit review ships at M4 as a drill-down (CM-16's mutation half and CM-17 still at M6). CM-15 ships with CM-3 wherever it lands, since CM-3's curated condition counts its unlinked hunks.
- **Appendix A.4 adds c0**, a tidying commit with an M1 test edit, and shows the new labels, the history and one-kind header, and a reading plan. c2 now carries the loosening of `totalOfEmptyIsZero()`, and c3 the `formatted(locale:)` hunk, both of which v0.3.1's commit view left unattributed. The PR-level output (A.1–A.3) is unchanged, and the "Begin/End Sample Markdown" block is untouched.
- **Appendix B** adds the verified sources (Beck, Fowler, the kernel and Git patch rules, Conventional Commits, Murphy-Hill, Herzig & Zeller, Tao & Kim, di Biase, AlOmar, RAID, Bavota, Bock et al., [Sun et al.](Sun%20et%20al%20ASE%202026.pdf), and the untangling tools), with the unverified parts marked.
- **The headline is now "the same review, for less effort"** (§1, new G-10). Reviewers who care already power through weak tooling, so the product aims to lower the cost of a good review, not to raise the result. New NG-8 rules out claiming more defects found.
- **SM-7 is effort-primary.** Its primary outcomes are time, lines read closely and false-alarm comments. Defects found is a pre-registered non-inferiority check, so a null difference is the expected result. A new secondary contrast tests the effort-exhaustion hypothesis on time-boxed large PRs. Appendix B adds the SmartBear/Cisco guidance, labelled as vendor material.

## Revision notes (v0.3 → v0.3.1)

- **SwiftMutator is the planned Swift mutation provider** (new SW-33 in §12.9). Its changed-line mode uses the same merge base as IN-1. Its outcomes are mapped onto TDR's: timeouts and doubtful kills are kept out of the killed and survived counts, and "not covered" is shown apart from survivors.
- **swift-mutation-testing is named as a decent alternative adapter**, with its strengths and its default operator subset.
- **New TQ-7 (P2):** mutants on changed lines killed only by new or modified tests, joined to matrix rows through the killing tests SwiftMutator records. It depends on every failing test being recorded **[U]**.
- **"Why mutation stays P2" was rewritten** around SwiftMutator. End-to-end cost on a PR stays unmeasured until M0, and a cheap M0 reading is now a second reason to pull mutation forward to M3.
- **Appendix B** lists SwiftMutator and Muter's status. The §1 instruments table, RP-2 and the M6 roadmap row name SW-33 and TQ-7.
- **§1 states the author's model:** coverage mainly drives test quantity, and mutation testing mainly drives test quality. It is tied to the two papers that fit it, and to TQ-3 versus TQ-4/TQ-7.

## Revision notes (v0.2 → v0.3)

- **Test-first review is no longer oversold.**
  - The header, §1, §2 (items 1, 4 and 5), G-1, persona P1, §6.1 and §15 now treat test-first review as a practice with a mixed measured payoff. In [Spadini et al. 2019](Spadini%20et%20al%202019.pdf) it found no more production defects and fewer production maintainability issues.
  - "Reviewers start in the wrong place" is gone, and the order is offered, never imposed.
  - The author's position is stated as a hypothesis: test quantity and quality have improved enough to revisit test-first review. That test quality limited the 2019 result is also stated as a hypothesis (§2 item 4, §6.1, §7.11), not as the paper's finding.
  - The one 2019 finding that favours a test-first reading, more test defects found (odds ratio 3.49), is now cited in §2 item 5.
- **The literature claims were corrected against the papers.**
  - §15.1 now gives 92 developers, the odds ratios, and the four barriers with their counts. Poor test quality was the least cited in the survey, but came up with 6 of 9 interviewees.
  - "No tool support" was replaced by the barrier actually named: the review tool sets the file order.
  - The arXiv 2603.15935 claim is now quoted with its population (six projects, preprint).
  - Two v0.2 claims are marked **[unverified]**.
- **Test quality is first-class (§7.11, new `TQ` prefix).**
  - TQ-1, TQ-5 and the not-run line of TQ-4 are P0. TQ-1 builds a test-quality block from matrix rows (N1/M3/M5/M10 against N3/M1/M2/M2s), and TQ-5 rules out any score.
  - TQ-2, TQ-3 and TQ-6 are P1: narrow assertion checks, coverage context, and evidence-driven lead order.
  - TQ-4 (mutation) is P2. RP-2, FI-9 and Appendix A.1/A.3 were updated to match.
- **Mutation's role is explicit.** TK-13 is the strongest available evidence of how sensitive the tests are to the changed lines. It stays P2 on cost, and it is the first pull-forward candidate (to M3) if VA-7 fails.
- **Validation:** VA-7 checks whether test quality in the M0 random-sample corpus is high enough today (it has no baseline, so the improvement itself stays untested), with a reposition-toward-exposing-weakness kill criterion. SM-13 stratifies SM-1, SM-5 and SM-9 by instruments independent of the matrix (coverage, mutation score). SM-7 takes test quality as a covariate and adds a pre-registered secondary contrast, TQ-6 lead order against hunk-first, which is what tests the revisit. G-8 and the new G-9 carry this into the goals.
- **Risks:** RK-18 is new: test quality in the wild may be too low, and AI-generated tests raise quantity, not necessarily quality. RK-19 is new: leading with tests may cost production maintainability findings, as in 2019. RK-2, RK-5 and RK-16 were updated.
- **Roadmap (§16):** M0 takes VA-7's profile, freezes the SM-13 strata and measures mutation cost. M1 adds TQ-1, TQ-5 and TQ-4's not-run line. M3 adds TQ-2, TQ-3 and TQ-6. M6 adds the full TQ-4, and TK-13 and TQ-4 move to M3 if VA-7 fails.
- **Appendix B** adds the verified test-quality literature, for and against, with preprints labelled and adoption-trend figures marked unverified.

## Revision notes (v0.1 → v0.2)

- **Toolkit reframing throughout.** TDR is now the method ("start from the tests"), and the behavior matrix is one instrument among several. The summary, problem, goals, non-goals, personas and use cases were rewritten. §8 adds the provider contract, before/after deltas for lint, architecture and metrics, the joined hunk view, SARIF in and out, matrix-standalone (TK-2) and no-combined-score (TK-10) as P0 constraints. SwiftLint, SwiftProjectLint (described from its README), complexity metrics and pbt-seeds are specified in §12.9.
- **Toolkit is P1 (M2), not P0.** M1 proves or kills the matrix alone. SM-9, the three-arm SM-7 study and VA-4 test whether the matrix adds anything beyond lint plus metrics.
- **The rule table is closed and total:** a closed level list (with `verify`, `uninformative`), wildcards restricted to determinate outcomes, an exhaustiveness test, the Z1 catch-all.
  - New rules: S3 (masked regression), M9–M11 (holes in the modified rows), X1r (replaced spec), X5, U8/U9, B1, CR1.
  - M2 now fires only when assertions are looser, changed or unknown. C5 never overrides a determinate flip. N3 and C1a default to `note`, and C1a is one row per hunk.
- **Silenced tests need no forcing**: R00/R10 use the base test tree. FR-28 and `force_run` were removed. XPASS mapping added (SW-1a).
- **The repetition protocol was rebuilt**: run once, then rerun only flipped and decisive hybrid cells in fresh processes, with the detection power disclosed. Comparisons are like with like (EX-6). Serial confirmation (EX-7). This resolves the k × whole-suite cost contradiction.
- **The MVP can meet its exit criteria.** Static and stack-frame where-to-look and the hunk view are P0. Coverage-dependent rules are disabled with their reason in M1. Appendix A is now a consistent golden fixture.
- **Noise and anti-gaming controls:**
  - clustering by cause and visible caps for the matrix and per provider (the Daikon trap across tools);
  - base config by default;
  - `config-change` and `suppression-added` evidence;
  - X2 raised in test-only PRs.
- **Evaluation design fixed.** Precision comes only from a random-sample arm, with lower-bound and blind-adjudicated figures, a Wilson bound and a minimum n. Answer keys record judgements, not rule IDs. Validation assumptions and kill criteria were added (§5).
- **Security now covers integrity**: the harness-forgery limit is stated in every report, the list of untrusted steps includes manifests, plugins and macros, and CI mode is Linux-only until a macOS isolation mechanism is named.
- **Language neutrality and identity repaired.** The core speaks in load units and capability flags. ID-3/SW-5a handle key collisions. v1 gives one row per parameterised test. Compile repair separates `DNC(unit)`, `DNC(collateral)` and `DNC(target)`.
- **Commit mode handles real histories**: base-advance merges, fixup folding, revert pairing, span widening, bisect by default, the D-red TDD arc, and a Regression label.
- **Housekeeping:**
  - area-prefixed IDs plus a doc-lint, which fixes the broken FR cross-references;
  - `merge readiness` removed;
  - the arXiv claim requalified;
  - [V] scoped to an uncommitted probe;
  - a toolchain matrix, distribution, privacy and accessibility added;
  - descriptive statistics and the "obvious" risk cut;
  - prior art moved to an appendix.
