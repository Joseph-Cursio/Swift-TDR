# ShrinkProbe/RealPackages: SW-20 on real property tests (#18)

`Probes/ShrinkProbe` measured the shrink on synthetic shapes. This probe asks the question it left open:
how long does a failing property's shrink take in real packages, and does revid's watchdog (120 s
without a test event, E16, E110) ever stop one?

Building and testing these packages runs third-party code, so everything here runs in the Tart VM
`revid-corpus` (`Probes/EnvProbe/Keychain/vm.sh`), never on the host. The package search and the static
reads (`props.py`, `mutate.py sites`) are git-only.

## Packages

GitHub code search for manifests that depend on `x-sheep/swift-property-based` found 31 public
repositories (2026-12-10). `pbt-vm.tsv` has 13 of them, picked by hand rather than at random: every
repository with at least 13 `propertyCheck` uses under a test directory, except that only four of
Tyler-Keith-Thompson's ten such repositories were taken (Grafluent, RESTService, GrafluentCollections,
HTTPErrors). The SHA is each default branch's HEAD on 2026-12-10.

No package turns the library's shrinking trait off. swift-property-based enables it by default on
Swift 6.2 and later (the `EnableShrinking` trait, in 2.0.0 through 2.1.0), and porthole also adds
`.shrinking` to its suites. Some properties still cannot shrink:

- **HTTPErrors and RESTService:** every property test (23 and 111, 134 of the 956) takes only a seed
  from `Generator<UInt64, Shrink.None<UInt64>>`. `Shrink.None` offers no candidates, so a failure
  reports the seed it drew.
- **core-swift and PhantomTrace:** some properties use `Shrink.None` generators too.

Three did not build in the VM, so 10 were measured:

- folio: its binary target's `.xcframework` is not in the repository.
- core-swift: two files fail to compile.
- Rasm: `#expect` expansions exceed the type checker's scope limit.

The resolved library versions were 2.1.0 (5 packages), 2.0.1 (4) and 2.0.0 (1, DefAIke). 2.1.0 changes
only how errors propagate; its shrink loop is still uncapped.

## Method (`pbt-vm.sh`; its header has the details and caps)

The VM had macOS 27.0 (26A428), 6 vCPUs and 10 GiB. It used Swift 6.4 (swiftlang-6.4.0.34.1) and the
release build of revid `04a656e`. Per package:

1. **Build:** the tests, in debug with swiftbuild, as revid builds them.
2. **Green run:** one `swift test` of the property tests. `props.py` lists them: `@Test` functions whose
   span contains `propertyCheck`. A test red in this run is left out of what follows.
3. **Mutants:** single-line operator mutants of the production code the property tests import
   (`mutate.py`, in SHA-256 rank order). After each mutant, the property tests run again. A property is
   red if it fails, or is still running when its process ends.
4. **Alone runs:** up to 3 red property names per mutant run alone (`--filter '[./]<name>\('`), as
   EX-9 reruns a test. The alone run's testStarted-to-testEnded time is the trial plus the whole shrink.
   (`mutants.tsv`'s `red` column also counts names, so tests that share a name count once.)
5. **revid:** the mutant whose alone run took longest becomes a two-commit repository (base: the
   mutant; head: the SHA). That repository goes through `revid pr --config docs/corpus/revid.yml` at the
   default watchdog.

A run stopped at its cap would be read from the per-target live streams (E110), and a mutant whose run
stopped with nothing red would be recorded as `stopped`, not `survived`. No build, property-test or
alone run reached its cap, so that path was not used.

Two `revid pr` runs did reach the 3,600 s cap, both on crash mutants. `pbt-revid-vm.sh` reran just those
two with a 14,400 s cap. It also keeps a stopped run's streams. Both finished, in 4,258 s and 8,137 s.

`pbt-repeat-vm.sh` reruns named properties alone on a mutant, a set number of times, with the library's
shrinking on and then off (the dependency given `traits: []`). It was used twice:

- `pbt-repeat-vm.tsv`: the 8 crash-cut properties that had looked longest in their mutant's run, 3 times
  per mode (`results/repeat.tsv`).
- `pbt-repeat-cuts-vm.tsv`: Grafluent m5's three `FlowsPropertyTests` properties that read CRASH in
  `revid pr`, 8 times per mode, each stopped after 300 one-second polls (`results/repeat-cuts.tsv`).

Neither job has a working off half, so no result here compares shrinking on and off:

- **First job:** its off builds took 2–8 s and compiled no PropertyBased module, so swiftbuild kept the
  earlier build and shrinking stayed on. The script now removes `.build` before the off build. It also
  checks each mode with a sentinel property that always fails: shrinking is on when the sentinel's
  report says "shrunk down from". A mode whose sentinel disagrees with its label does not run its names.
- **Second job:** the off build was clean, but its sentinel still shrank (13 steps), so the off half did
  not run. Grafluent's dependency SwiftPRNG declares swift-property-based with its default traits.
  SwiftPM most likely enables a trait that any package in the graph asks for, so the root's
  `traits: []` cannot turn `EnableShrinking` off there.

`pbt-sample-vm.sh` answers the second job's question another way. It runs a property alone, and when the
run is still going after 60 one-second polls (about 61 s), it samples every process under `swift test`
for 5 s and stops the run. It does not itself check that the stream is silent; the live streams of the 4
runs it sampled ended at the property's testStarted. Frames in PropertyBased's shrink loop mean a
shrink; frames in its trial loop over the code under test mean a trial still running. It ran twice:
`globalCuts`, `mediumGlobalCuts` and `connectivity` up to 8 times each (`results/sample-runs.tsv`), then
`globalCuts` alone up to 20 times, stopping at 2 sampled runs (`results/sample-globalcuts-runs.tsv`).
The heaviest stacks are in `results/sample-stacks.txt`.

Reading the results:

- `reds.py` lists every red property test by full ID (`results/reds.tsv`): its status and seconds in
  the mutant's run, the shrink's accepted steps, and its own alone outcome. A test still running when
  its process died is timed to the next target's runStarted (`cut_off`): a stream file holds one run
  per test target, one process after another. `pbt-vm.sh`'s `durations.py` timed it to the file's last
  event, which overstated crash-cut tests and fed the mutant pick; it is fixed now. The steps come from the
  library's "(shrunk down from … after N iterations)" message in the stream. `alone.tsv` is not a
  substitute: it keeps the longest same-named function's result, and suites here share names such as
  `roundTrip` and `matchesSet`. The `--filter` also selects same-named tests that are not property
  tests, so `reds.py` keeps only props.py's tests, matched on name and file.
- `summarize.py` gives one line per revid run (`results/revid.tsv`). `gaps.py` gives the longest silence
  and the longest test in each arm stream. Both match property tests on name and file: remix-llm has
  four tests named `silencio`, and only one is a property test.
- `repeat.py` gives one line per repeat run, read from its stream's file name and contents
  (`results/repeat.tsv`, `results/repeat-cuts.tsv`).
- `durations.py` reads a stream.

Run 1: 2026-12-11 01:01–07:01 UTC. The reruns are dated in `results/meta-revid-rerun.txt`, and the
repeat runs in `results/meta-repeat.txt` and `results/meta-repeat-cuts.txt`, the sampled runs in
`results/meta-sample.txt` and `results/meta-sample-globalcuts.txt`.

## Results

**Mutants.**

- 99 tried: 56 survived, 39 turned at least one property red, 4 did not compile.
- 9 of the 39 crashed the test process (a trap).
- Across the 39 there were 160 red results (`results/reds-summary.txt`) from 150 distinct property tests.
  105 failed, and 55 were still running when a crash ended their process.

**Failing shrinks are short.** Of the 105 failures (97 distinct properties):

- **61 shrank:** a median of 8 accepted steps, at most 89. The longest, its shrink included, took
  3.106 s inside the mutant's full run (Grafluent m6 `lanczosAgainstDense`, 20 steps).
- **43 named an input without shrinking it:** 41 from the `Shrink.None` seeds of HTTPErrors and
  RESTService, plus 2 more.
- **1 named no input.**

Every failure finished inside the full run in at most 3.106 s.

**Crash-cut properties were cut early.** A stream file holds one Swift Testing run per test target, one
process after another. A property still running when its process trapped stopped before the next
target's run started (`reds.cut_off`). By that bound, 36 of the 55 were cut within 0.287 s of their
start. The other 19 were in their file's last run, so the stream cannot bound them and only that run's
wall time does: porthole m1 (3 properties, 2.1 s), teleprompter m12 (6, 2.2 s) and remix-llm m5
(10, 11.3 s).

**Alone runs** (up to 3 red property names per mutant, as EX-9 reruns a test) covered 85 of the 160:

| In the mutant's run | Alone | n | Longest alone |
|---|---|---|---|
| failed | failed | 55 | 0.520 s (DefAIke m9 `matrixGatesFailClosed`) |
| running (process died) | running (died again) | 13 | 0.463 s (2 more in their file's last run: alone walls 2.2 and 2.3 s) |
| running (process died) | passed | 17 | 51.8 s (remix-llm m5 `propriedade36`, a slow passing property) |

- The longest alone run's wall time was 54.4 s, against the 300 s cap.
- **25 crash-cut properties never ran alone in `pbt-vm.sh`.** 15 were cut within 0.287 s of their start.
  The other 10 were in their file's last run, bounded only by its wall: 2.1 s (porthole), 2.2 s
  (teleprompter) and 11.3 s (remix-llm). `pbt-repeat-vm.sh` reran 8 of the 25 alone, 3 times per mode,
  so 6 times each, all with shrinking on (`results/repeat.tsv`). These 8 had looked long under the
  earlier measurement, which ran to the stream's last event (11–58 s):

  | Mutant | Properties | Mutant's run | Alone (each run) |
  |---|---|---|---|
  | Grafluent m5 | `undirectedMaximumFlows`, `gomoryHu`, `minimumCostMaximumFlow` | cut within 0.19–0.29 s | passed, ≤ 0.243 s |
  | Grafluent m3 | `property` (BronKerboschEventsTests), `trianglesAgainstTriples`, `directedThenUndirected` | cut within 0.16 s | passed, ≤ 0.176 s |
  | GrafluentCollections m3 | `matchesSet` (TriePropertyTests), `matchesTrie` | cut within 0.08 s | trapped, within ≤ 0.089 s |

  - **Grafluent's 6 were bystanders.** Alone, they pass on the mutant. In the full run they were among
    the 8 tests their target's process had started when another test in that process trapped.
  - **GrafluentCollections' 2 trap themselves.** All 12 of their processes died with the property still
    running, no issue recorded, and "Fatal error" in the log.
  - **Neither outcome depends on shrinking.** These runs pass or trap. This job's off half kept
    shrinking on (Method).

The synthetic probe found that a shrink passes 120 s only when body cost × candidates does (for example
≤ 50 structs with a 14 ms body). No failure here comes near that:

- inside a full run, every one of the 105 finished within 3.106 s, 39 times short of 120 s;
- alone, the 55 that ran alone failed again within 0.520 s, 231 times short.

**Through `revid pr`** (`results/revid.tsv`):

| Package | Mutant (kind) | Property rows' R00 | TIMEOUT cells | Longest silence (s) | revid wall (s) |
|---|---|---|---|---|---|
| Grafluent | m5 (crash) | CRASH 3 | 6 (R00, not property tests) | 121.7 | 8,137 (rerun) |
| RESTService | m2 (failure) | FAIL 1 | 0 | 5.5 | 734 |
| GrafluentCollections | m3 (crash) | CRASH 4 | 0 | 2.6 | 869 |
| HTTPErrors | m1 (crash) | CRASH 2, UNATTRIBUTED 1 | 0 | 1.2 | 1,008 |
| PhantomTrace | m6 (failure) | FAIL 5 | 0 | 18.8 | 372 |
| SwiftDEBot | m8 (failure) | FAIL 1 | 0 | 2.3 | 382 |
| teleprompter | m12 (crash) | CRASH 3 | 0 | 3.3 | 2,057 |
| porthole | m2 (failure) | FAIL 3 (and 1 SKIPPED, unchanged) | 0 | 3.0 | 204 |
| remix-llm | m5 (crash) | CRASH 1 | 2 (R00 and R11, not a property test) | 121.4 | 4,258 (rerun) |
| DefAIke | m9 (failure) | FAIL 2 (1 already red at the SHA) | 0 | 18.6 | 719 |

- **No property row read TIMEOUT.** 8 runs had no TIMEOUT cell at all. Their longest silence was 18.8 s
  (PhantomTrace R00), and two passing tests ran through it: a 34.3 s property test and a 39.8 s test that
  is not one.
- **The two reruns' 8 TIMEOUT cells are hangs and a slow test, not shrinks:**
  - **Grafluent m5 (6 cells, R00 only):** the example tests `fl248`, `fl499` and `fl500`, in two suites.
    Each holds a fixed 3- or 4-vertex graph. On the mutant (`while a >= 0` became `while a > 0`) they
    never end: all 18 of their alone runs went silent until the watchdog stopped them at 120.7–121.7 s.
    At the SHA (R11) the same tests pass alone in under 2 ms.
  - **remix-llm (2 cells, R00 and R11):** `cadaFlagSozinha`, an audio-render test with no
    swift-property-based generator. It reads TIMEOUT at the unmutated SHA too. In R11's full run it was
    still running after 1,146 s. When every other test had ended, its process went 121.0 s silent, the
    watchdog stopped it (E111), and its alone rerun was stopped at 121.0 s. That is SW-20's general
    case: a slow test that writes nothing.
- **A stress test, not a property, was stopped alone too:** Grafluent's `denseDoubleGlobalCuts`
  (FlowsPerformanceTests), silent 120.7 s after its own 60 s time limit had been exceeded. Its row reads
  NOT-RUN at both arms, as do 472 more. Grafluent's manifest is not static, so revid mapped targets by
  the SwiftPM convention (D19, disclosed in the report). That mapping files the 321 tests under
  `Tests/<Module>Tests/Performance` under `<Module>Tests`, while the stream names their own
  `<Module>PerformanceTests` targets (declared with those paths). It also reads `Tests/Catalogs`, which
  no target builds, as a test target (152 rows).
- **One property was stopped alone by the watchdog, most likely by a hang, not a shrink:** Grafluent's
  `globalCuts`, in 1 of its 3 alone runs on R00 (121.0 s silent). The other two trapped within 0.07 s,
  and its cell reads CRASH. The suite has shrinking on, so the stop could have been a shrink. The
  stopped run itself was not sampled, but its reruns point to a hang:
  - **Rerun alone with shrinking on** (`results/repeat-cuts.tsv`, 8 runs each, stopped after 300
    one-second polls, 328–331 s of wall time): `globalCuts` and `mediumGlobalCuts`, a sibling on larger
    graphs, were silent until the cap in 3 and 2 of 8 runs. Every other run trapped on a precondition,
    each within 10 s of wall time. A trap ends the process, so it cannot shrink, and no run recorded an
    issue.
  - **Sampled while running** (`pbt-sample-vm.sh`, `results/sample-stacks.txt`): in 4 further alone runs
    still going after 60 s, 2 of each property, the live stream ended at the property's testStarted.
    Every sample of the thread running the test (3,396–3,430 per run) is in the library's trial loop
    (`PropertyCheck.swift:148–149`, inside `for _ in 0..<actualCount`), and below it in
    `nagamochiIbaraki`, the function the mutant changed. No sample is in the shrink loop (lines
    177–178, the same in 2.0.1 and 2.1.0). The mutant sends some generated graphs (at most 9 vertices
    for `globalCuts`) into a loop still running after 61 s, most likely the one that stops `fl248` (the
    same mutated line, 222).
- **The UNATTRIBUTED cells come from crashes, not shrinks:** HTTPErrors 16 (and CR1), teleprompter 18.
  Those are E101's crash reruns: teleprompter used all 100 rerun processes (680 s), HTTPErrors 46.
  That is #19's subject.
- **The mutant pick leaned toward crashes.** The pick is the mutant with the longest alone run, and 5 of
  the 10 picks were crash mutants. `pbt-vm.sh` timed a test cut short to the stream's last event, which
  inflated crash mutants' times. The pick also counts every test that shares a red property's name. With
  the corrected bound only GrafluentCollections' pick changes, to m1 instead of m3. m1's 1.5 s is a
  passing BTree `matchesSet` that shares the name; its own red properties failed alone in ≤ 0.003 s,
  after shrinks of 37 and 34 steps.
- **Few of these runs exercised a shrink.** 4 of the 10 picked mutants had a failure that shrank
  (PhantomTrace, SwiftDEBot, porthole, DefAIke: 9 failures that shrank, at most 89 steps). RESTService's failed
  without shrinking, and the other 5 were crash mutants.

**Slow passing properties are the closer call.** remix-llm's `propriedade36` passed in 55.2 s in the
green run, where other tests' events kept the longest silence to 25.6 s. Alone it ran 51.8 s with no
event in between: 43 % of the default watchdog. A watchdog under about 52 s would stop that alone run.
In the `revid pr` rerun it took 200.0 s on R00, in a process running 262 tests (longest silence 59.8 s). DefAIke's
slowest passing property took 23.2 s.

## What this does not answer

- **The sample is small and not random:** 10 packages, 4 of them from one author, and single-line
  operator mutants rather than real regressions.
- **Not covered:** debug builds only, macOS only, Swift 6.4 only.
- **Expensive structured inputs:** none of these properties combines a costly body with a large
  structured input, the case the synthetic probe showed can pass 120 s.
- **No slow property failed.** Every failure came from a cheap body. A failing shrink of a property as
  slow as `propriedade36` (about 0.43 s per evaluation) was not measured.
- **Not independent trials:** the 105 failures are not 105 independent draws. They come from 30 mutants
  in 10 hand-picked packages (the 9 crash mutants gave none), and only 61 of the failures shrank. If the
  10 packages were a random sample, 0 of 10 would bound the share of packages with a long shrink at about
  26 % (one-sided 95 %). They were hand-picked, 2 of them cannot shrink at all, and each was tested
  through a few mutants, so no rate is claimed.
