# The M0 random-sample corpus

This directory is §13.3's random-sample arm as M0 draws it (§16 M0; the decision and its reasons are E107 in
[../execution-decisions.md](../execution-decisions.md)). The `corpus` tool writes these files
(`swift run corpus <subcommand>`). It stops at the run sheet with its key columns empty: VA-7's PR-type labels,
the answer key and every other judgement are filled in by people, and committed before the draw's first run.

## Workflow

```bash
swift run corpus frame --as-of 2026-12-01                      # network (gh): frame.json, frame-repos.jsonl
swift run corpus draw --name tuning-1 --split tuning --repos 40 --per-repo 3   # network for missing prs/*.json
swift run corpus draw --name tuning-1 --replay                 # offline: recomputes draw.json, exit 1 if it differs
swift run corpus fetch --draw tuning-1 --clones ~/corpus-clones   # network: full clones, pull refs, submodules
swift run corpus screen --draw tuning-1 --clones ~/corpus-clones  # offline: screen.json, sheet.tsv
swift build -c release                                         # TD-Review from this same checkout, just before build
swift run corpus build --draw tuning-1 --clones ~/corpus-clones --td-review .build/release/td-review   # runs third-party code
swift run corpus sheet --draw tuning-1                         # regenerates sheet.tsv, keeping the key columns
swift run corpus ledger                                        # the draws: split, m, k, PRs, opened
```

1. **frame**: `packages.json` from SwiftPackageIndex/PackageList at a pinned commit (`--packagelist <sha>`, or
   the current `main`, recorded), every URL screened through GitHub's GraphQL API with `gh`. `--as-of` is
   required and must be a past UTC day (the window is closed); the window is `--window-days` (730) ending on
   it, by the UTC day of `mergedAt`. The split share is `--tuning-permille` (300). The frame is frozen once a
   draw exists (each draw records its digest, and a draw under another frame is refused); `--force` replaces
   it before that.
2. **draw**: m repositories of a split by seeded hash rank, then up to k ordinary PRs from each, never a PR an
   earlier draw took. Missing `prs/<database_id>.json` files are fetched first, unless `--offline`. A drawn
   repository GitHub no longer resolves, refuses access to (FORBIDDEN), or resolves to another `database_id`
   stays in the draw with 0 PRs and is printed as unavailable. The name is a plain directory name (letters,
   digits, `.`, `_`, `-`). The ledger entry is written before the draw's files; a `draws/<name>` left without
   one by an interrupted draw is refused until removed, and a draw is refused (nothing written) when
   `ledger.json` changed while it fetched, since another command wrote it: draw again. Commit the draw (its directory, `ledger.json` and the new `prs/` files) before
   anything else reads it.
3. **fetch**: a full clone per drawn repository under `<clones>/<database_id>` (or a fetch when present), each
   PR's `refs/pull/N/head` as `refs/corpus/pull/N`, any missing commit by name, and the submodule commits the
   landed pair needs (at the merge commit, its first parent and the landed base the screen will read). The
   clones directory must be outside this repository and any other git work tree: clones are never committed.
   Git fetches over https only, never prompts, ignores your global and system git configuration (so an
   `insteadOf` or `http.proxy` in `~/.gitconfig` does not apply; a proxy comes from `https_proxy`), and
   refuses a submodule path that leaves the clone or passes through a symbolic link. A command whose
   connection fails is tried again after 2, 4 and 8 seconds. Nothing stops the other repositories from being
   fetched; the summary then counts the PRs with objects the remote does not have, and names apart from them
   the repositories (`not fetched`) and PRs (`not fetched in full`) whose fetch got no answer. If there are
   any, fetch exits 3: run it again before the screen. A repository that is gone from GitHub is among them on
   every run; its line gives git's message.
4. **screen**: per PR, the merge method and the landed pair from the clone, then the static screen (no manifest
   is run). Writes `screen.json` and regenerates `sheet.tsv`. A merge commit that is not in the clone reads
   `missing-commit` only when a fetch got the remote's answer that it has none (fetch notes the answers per PR in
   the clone's `.git/revid-corpus/`); with no clone, or with the merge commit or the pull ref absent and no
   answer, the PR reads `not-fetched` and is named: fetch, then screen again. A PR already built on another landed pair (a
   re-screen after the pull ref was fetched moved it) is printed as `stale-pair:`.
5. **build**: `td-review pr --tier 0` on each screened PR's landed pair, one at a time, with `--resolution-cutoff
   <merged_day>`, `--config docs/corpus/revid.yml` and `--quiet`. Writes `build.json`, `build-timing.json` and
   `sheet.tsv` after each PR, so a stopped build resumes where it stopped. `--only owner/name#N,...` limits it
   to some PRs (and retries `infra` or `tool-error` ones); a PR it names with no clone or landed pair is
   refused before anything runs. One draw is built by one toolchain line, one `td-review --version`, one TD-Review
   binary and one `revid.yml` (both by SHA-256). Before the first PR runs, the binary's `td-review rules` must
   equal this checkout's rule table (build TD-Review from the same checkout, just before), and an existing
   `sheet.tsv` must read. Each entry records the landed pair it was built on: when the screen later names
   another, the sheet reads `stale-pair`, a tuning draw rebuilds it and an evaluation draw keeps it.
6. **sheet**: fill in the key columns, commit, and regenerate with `corpus sheet` whenever needed: the key
   columns already filled in are kept, by PR id. Save the sheet as UTF-8 (or UTF-16 with a byte-order mark)
   with its header row. Cells a spreadsheet quoted are read as it wrote them (a line break or tab in a cell
   becomes a space, `""` reads as `"`), and a key holding a `"` is written back quoted. A sheet without the
   `pr` header or a key column, with a quoted cell left open, with a row whose first field is not a PR id, or
   with keys for a PR the draw does not have, is refused rather than overwritten.

`--corpus <dir>` points any subcommand at another corpus directory (default: `docs/corpus` of the git
repository holding the current directory); a `--corpus` directory that does not exist is a missing input.
Refusals, missing inputs, git and host errors exit 2; a replay that differs exits 1; a fetch that could not get
everything exits 3.

## The replay check

`corpus draw --name <n> --replay` recomputes the committed draw offline from `frame.json`,
`frame-repos.jsonl`, the committed `prs/` files, the earlier draws in ledger order and the parameters and tool
identity in its ledger entry, and compares the bytes with `draws/<n>/draw.json`, and the frame's digest with
the one the ledger entry recorded (the digest is compared first). Byte-identical under the same frame prints
one line and exits 0; otherwise it prints the frame line or the first line that differs and exits 1. A changed
frame that cannot be recomputed at all (it selects a repository with no committed PR file, or another window)
prints the frame line and why, and exits 1 too. Anyone with the repository can run it; no network is used.

## Evaluation draws are opened once

Static screens (`fetch`, `screen`, `sheet`) may run on any draw. `corpus build` is a tool run: on an
evaluation draw it refuses unless

- `--open` is passed, and
- the checkout has no tracked change outside the corpus outputs (`revid_dirty` false: an uncommitted
  `revid.yml` or `contamination.json` counts), and
- the draw's directory has no uncommitted or untracked change in this repository (so the PR list and the key
  sheet are committed first), and its `draw.json` is tracked.

It then records `opened` in `ledger.json` before the first PR runs, with `opened_revid_commit` (`git rev-parse
HEAD` of the checkout `corpus` runs in, not read from the binary: `td-review --version` names no commit) and
`opened_revid_binary` (the `--td-review` binary's SHA-256). The binary is tied to that checkout only by its rule
table, which must match; build it with `swift build -c release` from the same clean checkout right before. An opened
draw is never redrawn, and a built PR of an evaluation draw is never rebuilt; a later `build` resumes the PRs
not built yet (the build's own `build.json`, `build-timing.json` and `sheet.tsv` may then be uncommitted, but
not deleted). A later `build` of an opened draw whose `build.json` is missing, or says `not-run` for a PR
`build-timing.json` shows was run, is refused: restore `build.json` from git. Tuning draws
need no `--open` and may rebuild PRs named in `--only`.

## Safety

`corpus build` builds and tests third-party packages: their manifests, build plugins, macros and tests run as
the current user, with network access for dependency resolution (§10.3, NFR-8, NFR-9). Run it in a
VM that holds no credentials (no SSH keys, no `gh` login, no keychain items, no cloud tokens) and no files you care
about, and start the VM with clipboard sharing off (`docs/m0-measurements.md`, "macOS isolation"). A separate macOS account
is weaker: log in to it, since tests started in it with `sudo` can still act as your own account. `docs/corpus/vm-build.sh <draw> <clones> [build options]`
does this in a Tart macOS VM (default image `ghcr.io/cirruslabs/macos-golden-gate-xcode:27`): it builds
this repository's committed `HEAD` in the guest from a git bundle, shares the clones read-only, hands the host's
build records in (a record the host lacks is removed in the guest, so deleting a tuning draw's `build.json` and
`build-timing.json` rebuilds it from scratch, as a new TD-Review binary requires), and copies the guest's back only after checking each is a small regular file that parses and
that `ledger.json` changed only in the draw's opening. tuning-1 was built this way. `frame`, `draw`, `fetch` and `screen` run nothing from a
corpus repository (`fetch` runs git with hooks disabled).

## Files

Every JSON file is pretty-printed with sorted snake_case keys and a trailing newline; every JSON Lines file
holds one compact sorted-keys object per line. Arrays are in the order each format states (`merge_parents` in
parent order, since the first parent is the landed base), and absent values are omitted, not
written `null`. Two runs on the same inputs write the same bytes (NFR-1); timing lives only in
`build-timing.json`.

### `contamination.json`

`{"repositories": [...]}`: `owner/name`, sorted. These repositories (the M0 real-repository run's ten, plus
pointfreeco/swift-gen and x-sheep/swift-property-based, which the planted property fixtures read) are forced
into the tuning split, matched case-insensitively.

### `revid.yml`

Named as the tool was until it became TD-Review (E150), like the `revid_…` fields of the records below: every draw
records this file's SHA-256, so it is neither renamed nor edited.

The configuration every build passes to `td-review pr --config`: comments only, so no corpus repository's own
`.td-review.yml` applies and every PR runs on the profile defaults.

### `frame.json`

`format` (1), `source` (`SwiftPackageIndex/PackageList`), `packagelist_commit`, `packages_sha256` (of the
fetched bytes), `url_count`, `as_of`, `window_start`, `window_end`, `window_days`, `seed` (default
`PackageList@<commit>`), `tuning_permille`, `revid_commit` (`git rev-parse HEAD` of the checkout `corpus`
ran in), `revid_dirty` (tracked changes other than to the corpus outputs `frame.json`, `frame-repos.jsonl`,
`ledger.json`, `prs/` and `draws/`; an edited `revid.yml` or `contamination.json` counts), and `counts`: `by_status` (`eligible`, `excluded`), `by_exclusion` (`not-found`, `duplicate`,
`inaccessible`, `archived`, `fork`, `mirror`, `no-default-branch`), `by_split` (`tuning`, `evaluation`) and `contamination`.

### `frame-repos.jsonl`

One line per package URL, sorted by `url`: `url`, `database_id` (GraphQL `databaseId`; absent for `not-found`
and `inaccessible` repositories),
`name_with_owner`, `default_branch`, `default_branch_oid`, `status` (`eligible` | `excluded`), `exclusion`,
`merged_pr_total` (all-time merged PRs), and for eligible repositories `split` (`tuning` | `evaluation`) and
`split_reason` (`hash` | `contamination`).

### `prs/<database_id>.json`

One drawn repository's merged PRs: `database_id`, `name_with_owner`, `default_branch`, `as_of`,
`window_start`, `window_end`, `fetched_merged_total`, `outside_window_count`, `unavailable` (`not-found` |
`inaccessible` | `identity-changed`, when GitHub no longer resolves the repository to this `database_id`, or
refuses access to it; then no PRs), and
`prs`, the PRs merged inside
the window sorted by `number`: `number`, `merged_at` (as GitHub gives it), `merged_day` (its UTC day),
`base_ref`, `base_ref_oid`, `head_ref_oid`, `merge_commit`, `merge_parents`, `commit_count`, `author_kind`
(`user` | `bot` | `ghost`), `ordinary`, and `exclusion` (`bot`, `revert`, `retired-base-branch` (a base
other than the default branch that no longer exists), `not-default-branch`, `no-merge-commit`) when not
ordinary. Titles and bodies are never stored.

### `ledger.json`

`draws`, in creation order: `name`, `split`, `seed`, `repos` (m), `per_repo` (k), `as_of`, `frame_sha256`,
`revid_commit`, `revid_dirty` (a draw's dirty flag is here, not in `draw.json`), `rule_table`, `opened`, and
`opened_revid_commit` (the checkout's `HEAD` when opened) and `opened_revid_binary` (the `--td-review` binary's
SHA-256) once opened.

### `draws/<name>/draw.json`

`name`, `split`, `seed`, `m`, `k`, `repos_in_split` (M), `packagelist_commit`, `frame_sha256` (SHA-256 of the
frame's canonical encoding: `frame.json` followed by `frame-repos.jsonl` sorted by URL, as `corpus frame` writes
them; for a frame the tool wrote this is the files' bytes, while reformatting, unknown keys or reordered lines
do not change it), `revid_commit`, `rule_table` (no `revid_dirty`: see the ledger); `repos`, the drawn
repositories by
rank: `database_id`, `name_with_owner`, `rank_hash`, `prs_available`, `prs_drawn`, and `unavailable` when its
PR file records it; and `prs`, sorted by repository and number: `id` (`owner/name#N`), `database_id`, `number`, `url`,
`merged_day`, `merge_commit`, `merge_parents`, `head_ref_oid`, `base_ref_oid`, `commit_count`, and `inclusion`
(`repos_drawn`, `repos_in_split`, `prs_drawn_in_repo`, `prs_available_in_repo`): a PR's inclusion probability
is `repos_drawn / repos_in_split × prs_drawn_in_repo / prs_available_in_repo`.

### `draws/<name>/screen.json`

`name`, `revid_commit`, `revid_dirty`, `toolchain_line`, `rule_table`, and `prs` in draw order: `id`, `status`
(`screened` | `no-manifest` | `missing-commit` | `not-fetched` | `error`), `detail`, `merge_method` (`merge` | `squash` |
`rebase` | `fast-forward` (the merge commit is the PR's head or in its history; the landed base is the default
branch's commit before the push) | `unknown`), `landed_base`, `landed_head`, `reviewed_head` and
`reviewed_base` (when the pull ref was fetched), and when screened:

- `manifests_base/head` (manifest files at the package root), `manifest_selected_base/head`,
  `tools_version_base/head` (`6.0.0`, `unmarked` or `malformed`);
- `package_resolved_base/head`, `revid_yml_base/head`, `test_targets_base/head`, `layout_static_base/head`,
  `manifest_static_base/head`;
- `classes` (rows per change class), `randomised_rows` (every row flagged `randomised-inputs`, whatever its
  class: the package's property tests, a prevalence count), `randomised_changed_rows` (new, modified or
  expectation-rerecorded rows flagged `randomised-inputs`: VA-9 (a)'s count, not `randomised_rows`),
  `property_library_base/head` and `property_library_new_targets` (VA-9 (d)), `fuzz_target_files_head` (the
  Swift files at the landed head that declare `@_cdecl("LLVMFuzzerTestOneInput")`, nested packages included,
  submodules not, names spelled per D22; VA-9 (e); absent in a screen written before the scan);
- `changed_paths` (changed paths per path class: `production`, `test`, `test-support`, `resource/snapshot`,
  `manifest`, `provider config`, `other`; zeros omitted);
- `test_declaration_diff` and `inherited_field_diff` (`differs` | `same` | `not-compared`), with the raw
  `manifest_package_level` reasons and `gated_targets`;
- `strata`, sorted, from `dropped`, `silenced`, `modified`, `new`, `support-affected`, `test-support-paths`,
  `resource-or-snapshot-paths`, `test-declaration`, `no-test-change` (VA-7: no row modified,
  expectation-rerecorded, new, dropped or silenced), `no-test-target`.

### `draws/<name>/build.json`

`name`, `revid_commit` (`git rev-parse HEAD` of the checkout at the first batch, not of the binary),
`revid_dirty`, `rule_table` (the checkout's, which the binary's `td-review rules` was checked to match),
`toolchain_line`, `revid_version`, `revid_binary_sha256`, `revid_config_sha256` (of `revid.yml`), and `prs` in
draw order: `id`, `status` (`not-run` | `builds` | `builds-with-repair` | `base-broken` | `head-broken` |
`both-broken` | `infra` | `tool-error`), `detail` (why a PR was not run), `landed_base` and `landed_head` (the
pair TD-Review ran on; absent when it did not run), `exit_code` (absent
when TD-Review was killed by a signal: `tool-error`, the evidence naming the signal), `cause_base` and
`cause_head` (`compiler-or-language` | `dependency-resolution` | `cutoff-failed` | `platform` | `other`; a
cutoff TD-Review disclosed as "not applied" because SwiftPM refused the cutoff pins decides a broken side only when
no build line names a cause, since its failed resolve is a dependency failure the build's own error names; one
not applied because the first, unbounded resolve failed decides nothing on a broken side, which then reads its
build's cause or `other`),
`evidence_base` and `evidence_head` (the deciding line, absolute paths scrubbed), `cutoff` (the merge day
passed as `--resolution-cutoff`), `resolution_disclosures` (TD-Review's header lines about the cutoff or a missing
`Package.resolved`, verbatim), `repaired_files_base/head` (integers: the distinct files EX-4's compile repair
excluded, or left a test out of (E145), on that side; absent when TD-Review reported no repair for the side, and 0 when repair ran but touched
no file, for example when it only gave up a target). A side whose cutoff could not be met, or was not applied
for either reason, but that built records `cutoff-failed` with status `builds`, or `builds-with-repair` when no
rule names a cause for the repair (E81).

### `draws/<name>/build-timing.json`

Measurements only: `name`, `machine` (`model`, `cpu_count`, `os_build`), `batches` (`number`, `load_before`,
`load_after`: load averages around each `corpus build` invocation), and `prs`: `id`, `batch`, `wall_seconds`,
`suspended_seconds`, and TD-Review's `timing` block verbatim.

### `draws/<name>/sheet.tsv`

The run sheet: a header row, then one row per drawn PR in draw order: `pr`, `url`, `merged_day`, `split`,
`merge_method`, `landed_base`, `landed_head`, `strata` (comma-joined), `classes` (`class=count`, sorted; or the
screen status when not screened), `randomised_changed_rows`, `test_declaration_diff` (SW-9's two screen fields
in one word: `inherited-field` when screen.json's `inherited_field_diff` is `differs`, and the test
declarations are then not compared; otherwise `test-declaration` / `none` / `not-compared` for
`test_declaration_diff`'s `differs` / `same` / `not-compared`; empty when not screened), `build_status` (a
`build.json` status, or `stale-pair` when the entry was built on another landed pair than the screen's, with
no causes), `cause_base`, `cause_head`, and the key columns `va7_pr_type_labeller_1`,
`va7_pr_type_labeller_2`, `va7_pr_type_adjudicated`, `notes`, which people fill in by
[labelling-guide.md](labelling-guide.md), merged as [labelling-coordinator.md](labelling-coordinator.md) says.
Tabs, carriage returns and line feeds in any field are replaced by a space, and a field holding a `"` is quoted (`"..."`, inner quotes doubled). No TD-Review matrix output
(rows, cells, findings) ever appears here, so VA-7's labels stay independent of the matrix.
