# Labelling the corpus: the coordinator's manual

The labellers and the adjudicator work from [labelling-guide.md](labelling-guide.md) alone. This file is for the
coordinator: how the labelling is organised, how the packets and keys are made, and how the keys are read. The
decisions behind it are E118 in [../execution-decisions.md](../execution-decisions.md). Don't hand this file out.

The judgements are VA-7's PR type, for every drawn PR, and VA-8's commit marks, for every PR with at least 2 own
commits. For `tuning-1` (134 PRs) that is 134 PR types and 69 commit packets of 373 commits. 50 of those PRs (226
commits) have at least 2 buildable commits, and only they count for VA-8's curated share. The others are marked
too, so that which PRs get a packet says nothing about TD-Review's builds.

## Who

| Role | Who | Gets |
|---|---|---|
| Coordinator | anyone, a TD-Review author included | everything. Makes the packets, merges the forms, labels nothing, decides no definition |
| Labeller 1, labeller 2 | two people who are not TD-Review authors and have not seen TD-Review output for the draw | `labelling-guide.md`; `<L>/marks/`; once its form is back, `<L>/types/` |
| Adjudicator | a third such person | `labelling-guide.md` and `adjudicator/marks/`; once its form is back, `adjudicator/types/` |

No AI assistant labels or adjudicates (§13.1 keeps tool authors out of adjudication; the guide applies it to
labellers and to tools). The coordinator never hands out `coordinator/` (it maps packets to PRs and commits) or this
file.

**Pilot PRs need fresh people.** The pilot's labellers read its PRs' pages and discuss its disagreements, so their
main-round labels of those PRs would be neither message-blind nor independent. In the main round, a pair (and an
adjudicator) who took no part in the pilot labels the pilot's 10 PRs: make their packets with `--prs` the pilot list,
and the other pair's with `--prs all --exclude` it. If no such people are available, the pilot's people label them
too, `merge.py --exposed` writes `pilot-exposed` in their notes, and every figure is given with and without them
(`summarize.py --marks` prints VA-8's both ways; VA-7's share has no script yet).

## Blindness

What keeps the labellers blind, and what does not:

- The guide is handed out as a single file (`packets.py` copies it into the packet directory). It links nothing in
  this repository and tells labellers to open no file in it: the repository holds TD-Review's output about these PRs
  (`sheet.tsv`, `build.json`, `screen.json`, the sweep's history and record, `docs/m0-measurements.md`,
  `docs/execution-decisions.md`).
- **Two phases.** `<L>/marks/` holds the commit-marks form and the diffs. `<L>/types/` holds the PR-type form, whose
  links lead to pages that show the commit messages; give it to a labeller only once their marks form is back, and
  record the dates (nothing checks them). The adjudicator gets `adjudicator/marks/` (the diffs and
  `adjudicate-marks.tsv`) and returns its form before getting `adjudicator/types/`, whose form names the PRs.
- A diff carries no git metadata (message, author, date, commit or blob ids), but file contents can name the
  repository, the author, dates, PRs and commit messages (Xcode headers, README badges, changelogs, co-author lines).
  The guide forbids looking further and asks for `message seen` in `notes` when it happens. `merge.py` keeps notes,
  so such marks can be set aside.
- Packet names are `p` and 9 hex digits of a salted hash (a spreadsheet never reads one as a number); each labeller's
  rows are in their own order.
- `pilot.tsv` is committed with only `pr`, `role`, `position` and `rank`. The cells it was drawn by (test change,
  build status, commit count) are TD-Review output; `pilot.py` prints them to standard error only.
- The worked examples' PRs (from the M0 real-repository run) are left out by `packets.py`, so no draw's keys hold
  them.

## The pilot

`Probes/Labelling/pilot.py` takes 10 PRs of the draw by a SHA-256 walk with its own purpose (`<seed>|pilot|<repository
database id>|<number>`), with quotas over 8 cells: test change or not (the classification strata), builds or not
(`td-review pr --tier 0`), one own commit or more. One PR per repository, and none with more than 10 own commits; it
holds no revert. So it covers the main kinds of PR but not long histories, and the main round's time is best sized
per commit. The same walk's next two PRs per cell are the replacements, and a second pilot if a revision changes a
definition in parts A or B.

For `tuning-1` the cell `T/broken/single` has no PR left, so the pilot is 10 PRs with 6 commit packets (22
commits; 21 after the merge below is left out). Five of the six PRs count for VA-8.

After the pilot the labellers and the adjudicator decide the revisions; the coordinator edits the text they agreed,
names who decided in the change log, and sets the version to v1.0. A κ on 10 PRs is too noisy to be a bar: the
pilot asks whether each disagreement is explained by a gap in the guide that a revision closes.

## Commands

The scripts read only git objects of the clones `corpus fetch` made; they never check out a commit or run a corpus
repository's code, so they run on the host. Packets hold third-party code: `packets.py` refuses a directory inside a
git repository.

```bash
# the pilot list (offline; rewrites the committed file byte for byte; the cells go to stderr)
python3 -I Probes/Labelling/pilot.py tuning-1 > docs/corpus/labelling/tuning-1/pilot.tsv
# the pilot's packets
python3 -I Probes/Labelling/packets.py --draw tuning-1 --clones <clones> --prs docs/corpus/labelling/tuning-1/pilot.tsv \
    --labellers <L1>,<L2> --out <packets> --base-advance 'meech-ward/AsyncCoreBluetooth#2:4'
# the main round, two batches with their own packet directories: all PRs but the pilot's for one pair ...
python3 -I Probes/Labelling/packets.py --draw tuning-1 --clones <clones> --prs all \
    --exclude docs/corpus/labelling/tuning-1/pilot.tsv --labellers <L1>,<L2> --out <main> [--base-advance ...]
# ... and the pilot's PRs for a fresh pair (the same --base-advance as the pilot's packets)
python3 -I Probes/Labelling/packets.py --draw tuning-1 --clones <clones> --prs docs/corpus/labelling/tuning-1/pilot.tsv \
    --labellers <L3>,<L4> --out <fresh> --base-advance 'meech-ward/AsyncCoreBluetooth#2:4'
# per packet directory, after the forms come back and again after each adjudication form (a batch keeps the
# others' rows; --exposed only when the pilot's own people labelled the pilot's PRs)
python3 -I Probes/Labelling/merge.py --draw tuning-1 --packets <packets> [--pilot] [--exposed <pilot.tsv>]
swift run corpus sheet --draw tuning-1      # checks and normalises the run sheet merge.py wrote
python3 -I Probes/CostStudy/sweep/summarize.py Probes/CostStudy/sweep/history-tuning-1.tsv \
    Probes/CostStudy/sweep/sample-tuning-1.tsv Probes/CostStudy/sweep/results Probes/CostStudy/sweep/results/record.tsv \
    --marks docs/corpus/labelling/tuning-1/commit-marks.tsv > Probes/CostStudy/results/va8.md
```

**Merges.** `packets.py` prints a `check:` line for every merge commit inside a packet. `history.py` calls a merge a
base advance (CM-4, left out) only when the landed base holds its other parent. A merge whose other parent the
default branch reached later is also CM-4's: check in the clone (`git merge-base --is-ancestor <merge>^2
refs/heads/<default>`) and pass `--base-advance PR:k`. `meech-ward/AsyncCoreBluetooth#2`'s step 4 is one ("Merge
branch 'main' into dev", its second parent on `main`). `tuning-1` has 16 such `check:` lines in all.

**Fixups and reverts.** `packets.py` refuses a PR with a fixup step: CM-5's folding is not implemented (`tuning-1`
has none). Reverts are marked by their own diffs, and CM-5's pairing of a commit with its revert is not applied; the
curated count reads every mark. `tuning-1`'s reverts are in GraphQLSwift/DataLoader#37 (step 1) and
Nef10/swift-dependency-updater#243 (steps 11, 14, 17); report those PRs' curated verdicts with that caveat.

`packets.py` also prints a `check:` line for a diff that shows a file as binary when its name does not say it is
one: the clone's `$GIT_DIR/info/attributes` is still read, and such a file's text would be missing.

**merge.py** reads the forms from `<packets>/<L>/marks/` and `<packets>/<L>/types/` (or `--forms`). It accepts UTF-8
or UTF-16, skips blank rows, lower-cases labels and maps `behavior` to `behaviour`, and refuses duplicate, missing or
unknown rows. It writes `adjudicator/marks/adjudicate-marks.tsv` and `adjudicator/types/adjudicate-types.tsv`, and reads them back on every
run: a decision there is kept, an empty one is pending. Under a pilot version (`v0.x`) or with `--pilot` it writes no
key. Otherwise it writes:

- the run sheet's `va7_pr_type_labeller_1`, `_2`, `va7_pr_type_adjudicated` (the agreed type or the decision; empty
  while pending) and `notes` (`guide v1.0 | labellers A, B | pilot-exposed | 1: … | 2: … | adjudicator: …`);
- `docs/corpus/labelling/<draw>/commit-marks.tsv`: `pr`, `k` (the step in `history-<draw>.tsv`), `sha`, both marks,
  `mark_adjudicated`, `notes`, `guide_version`, `labellers`. A step left out with `--base-advance` reads
  `base-advance`.

It prints raw agreement and Cohen's κ with a 95 % bootstrap interval over PRs (commits are clustered in PRs), for
the eight types, for VA-7's grouping, for the commit marks, and for each labeller's own curated verdict.

## How the keys are read

- **VA-7.** The primary share is over `bug-fix` and `behaviour-change`, as VA-7 names them, the literal reading
  (CM-10 and §6.8 keep features apart). `feature` is reported beside it, alone and merged in, and `refactor`
  separately, as VA-7 says. `tests`, `maintenance`, `docs` and `unclear` are outside the share and counted. Shares
  are given over drawn and over buildable PRs (VA-7).
- **VA-8.** A PR is curated when every own commit (base advances left out) has an adjudicated mark and at most k
  (CM-3's, illustratively 1) are `tangled` or `unclear`. VA-8's figure is curated ÷ PRs with at least 2 buildable
  commits (tests build, or production only); `summarize.py` also gives it over PRs whose tests build at 2 commits or
  more. Marks made under a pilot version are refused.
- **SM-14** reuses part B on evaluation draws with decoy commits. Before such a draw opens, fix there: `structure`
  reads behaviour-preserving, and `behaviour`, `tangled` and an adjudicated `unclear` do not; decoys come as whole
  packets or every commit is shown alone, since neighbouring diffs are allowed in part B. These tuning-split marks
  are never SM-14 data (VA-8).
- **Order.** The keys are committed before any §7.7 rule is scored on the draw (VA-7). An evaluation draw's keys come
  before `--open` (E107).
