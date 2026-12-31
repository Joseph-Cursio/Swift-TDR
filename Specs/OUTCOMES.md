# Desired outcomes

What someone who reviews a pull request should be able to do with revid, the features that serve each outcome, and what is missing. **It is good at catching a test that was weakened to hide a bug, if both are in one pull request. If test code that many tests share is weakened and nothing breaks yet, it names the file that changed, but not that it is weaker. And on good pull requests, most of its warnings were wrong.**

It is for people who review pull requests of Swift packages, often written by AI agents, on their own Mac. Authors can also use it to check a change before they push it. revid (a placeholder name) runs the tests from before and after the pull request against the code from before and after it:

| | Old tests | New tests |
| --- | --- | --- |
| **Old code** | R00: how things were | R01: do the new tests notice that the change is missing? |
| **New code** | R10: does the change break what was tested before? | R11: how things are now |

From a test's results it makes a *finding*, such as "Regression" or "Demonstrates change", with a *level*. The levels that ask for a look are, from the harshest: *most-suspicious*, *suspicious*, *verify* (is this what you meant?) and *note*. *Expected* is good news, *neutral* means nothing to report, *uninformative* that a test proves nothing about the change, and *indeterminate* that revid can't tell. A test that wasn't edited and passes before and after is *held*. A test *with a known issue* uses Swift Testing's `withKnownIssue` to say that it expects a failure. [The rule table](../docs/rules.md) has every finding.

Each feature is listed once, under the outcome it mainly serves. A *gap* is something the docs promise that no scenario shows. A *mismatch* is something they promise that isn't so. *Not met* means that revid does what its docs say, or they say nothing, and it isn't enough. Only the gaps that matter most are listed. The page covers what works today, and names a plan only where it would fill something missing. Most of it was found on 29 and 30 December 2026, by using revid on small packages made for this and on [real pull requests](#how-this-was-measured).

In nine features half or more isn't settled: [the evidence](Features/report/evidence.feature), [nothing to compare](Features/report/nothing_compared.feature), [where to look](Features/report/where_to_look.feature), [tests that fail on the new code](Features/report/red_at_head.feature), [data files](Features/command/data_files.feature), [several packages](Features/command/several_packages.feature), [known issues](Features/rules/known_issues.feature), [expected values](Features/rules/expected_values.feature) and [tests that don't compile](Features/rules/does_not_compile.feature). There, `@wip` marks what should happen and doesn't yet, and `@undecided` what happens today and may not be right.

**Wrong docs:** [ten small points](https://github.com/Joseph-Cursio/Swift-TDR/issues/85) in the documents and in what revid prints are out of date or incomplete, among them 29 dead links in the design document.

## What to work on next

The most serious first, as judged from this page on 30 December 2026. The order is a suggestion.

1. **Some ways to weaken or break tests go unnoticed.** A pull request can empty a helper that many tests share, or make a mock always give the right answer. If nothing is broken yet, the report names the changed file but doesn't call it weaker, and the next pull request can break the code unseen. *Judging such a change: medium.* Three other cases are reported too mildly. Switching a test off is only a note, unless the pull request changes nothing but tests. *Small to medium, for changed comments.* Breaking a test that has a known issue, or deleting a whole test target, is only indeterminate. *Decisions first:* how should such a test be judged, and should removing a target be suspicious? Issues [81](https://github.com/Joseph-Cursio/Swift-TDR/issues/81), [86](https://github.com/Joseph-Cursio/Swift-TDR/issues/86), [72](https://github.com/Joseph-Cursio/Swift-TDR/issues/72) and [54](https://github.com/Joseph-Cursio/Swift-TDR/issues/54), outcomes 1, 2 and 3.
2. **Closing the terminal window leaves the pull request's code running.** It keeps your access to files and network, nothing stops a test that hangs, and nobody tells you. The README promises that everything is stopped. `revid clean` then removes the files, not the processes. *Fix, small. Stopping what a killed run left: small to medium.* Issues [67](https://github.com/Joseph-Cursio/Swift-TDR/issues/67) and [62](https://github.com/Joseph-Cursio/Swift-TDR/issues/62), outcome 9.
3. **Most of its warnings on good pull requests were wrong.** On 38 of them it gave 22 findings at suspicious or above, and 17 were wrong. All three at the harshest level were among them: changing an output on purpose, with its snapshot or list of values, reads "Regression masked". Reviewers who learn to skip that level also miss the weakened helpers that it does catch. *Decision first:* the design document plans *verify* for a changed snapshot. Should a changed list of values read so too? In both cases a value that was changed to hide a bug would drop to *verify* as well, because the results can't tell it from an honest one. *Then small.* The other causes are tests with a known issue (8 of the 17, all in one pull request), tidying and added test cases. Issues [60](https://github.com/Joseph-Cursio/Swift-TDR/issues/60), [72](https://github.com/Joseph-Cursio/Swift-TDR/issues/72), [87](https://github.com/Joseph-Cursio/Swift-TDR/issues/87) and [58](https://github.com/Joseph-Cursio/Swift-TDR/issues/58), outcome 5.
4. **It can blame the wrong change.** If you add `--base main` and your branch is behind, a colleague's bug fix on main reads as if you had deleted its test to hide the bug. Without the option it is right, except in a fork that is behind. And if a package next door in the same repository changes, that isn't mentioned, and the report says that the code is the same. *Fixes, small: a warning for each.* Issues [90](https://github.com/Joseph-Cursio/Swift-TDR/issues/90) and [84](https://github.com/Joseph-Cursio/Swift-TDR/issues/84), outcomes 1 and 7.
5. **Someone new gets no help to start, or to read the result.** The README has no requirements and no install steps, and there is no licence. The report in the terminal explains neither its codes nor its reasons. *A README section, which is drafted in the issue: small. A legend and a reason for each finding: small. Decision:* which licence? Issues [70](https://github.com/Joseph-Cursio/Swift-TDR/issues/70) and [65](https://github.com/Joseph-Cursio/Swift-TDR/issues/65), outcomes 6 and 10.

## 1. I can see what a pull request changed in behaviour, without working it out from the diff

- **Features:** [tests that nobody edited](Features/rules/unchanged.feature), [the first lines](Features/rules/headline.feature), [which finding is shown](Features/rules/primary_finding.feature), [the run as a whole](Features/rules/whole_run.feature), [tests that fail on the new code](Features/report/red_at_head.feature), [when there is nothing to compare](Features/report/nothing_compared.feature), [what each changed file counts as](Features/command/changed_files.feature), [data files that tests read](Features/command/data_files.feature) and [several packages in one repository](Features/command/several_packages.feature).
- **Works:** all 16 real pull requests from six packages ran without any settings. A pure clean-up read "0 of 16 tests change outcome". If the new code doesn't build, the first line says so, and the compiler's message follows.
- **Mismatches:**
  - a change in [a sibling package](https://github.com/Joseph-Cursio/Swift-TDR/issues/84) isn't listed, and the report says that both sides built the same code.
  - a result of an XCTest test that revid can't match to its source [is left out without a word](https://github.com/Joseph-Cursio/Swift-TDR/issues/33).
  - the README promises [the same report for the same commits](../README.md#running-the-matrix). It held in four of the six pull requests that were run twice. In the other two a test saves settings, and the second run [gave another answer](https://github.com/Joseph-Cursio/Swift-TDR/issues/82) and no longer reported a real regression. There are [rarer exceptions](https://github.com/Joseph-Cursio/Swift-TDR/issues/33) too.
- **Not met:**
  - a change that no test notices reads like a pure clean-up: "0 of 8 tests change outcome". Both add "whether they execute the change: unknown". Coverage, which would show whether a test runs the changed code, is planned.
  - a regression in a test that [has a known issue](https://github.com/Joseph-Cursio/Swift-TDR/issues/72) is only indeterminate, and isn't in the first line. In a test [on the flaky list](https://github.com/Joseph-Cursio/Swift-TDR/issues/75) it is only a note, even if the test fails every time.
  - when revid runs old tests on new code, or new on old, tables and documents [outside the test target](https://github.com/Joseph-Cursio/Swift-TDR/issues/79) stay with the code, not with the tests. That hid the proof in one of the 16 pull requests, and raised a false alarm in another.
  - a test that fails because [its data file was edited](https://github.com/Joseph-Cursio/Swift-TDR/issues/66) is only a note. The first lines name the file, but don't say that a test fails.
  - on the default branch, where there is [nothing to compare](https://github.com/Joseph-Cursio/Swift-TDR/issues/76), the report opens as it does for a harmless change.
  - if more than a fifth of the tests [failed before](https://github.com/Joseph-Cursio/Swift-TDR/issues/59), nothing is judged, and the failing tests aren't named.
- **Gap:** no scenario shows that a test run which prints nothing for [120 seconds](../README.md#running-the-matrix) is stopped. It wasn't tried.
- **Open questions:** should the first line count a test that fails on the old code only [because of a changed helper](https://github.com/Joseph-Cursio/Swift-TDR/issues/54)? And should a test that the settings list as flaky count among [those that failed before](https://github.com/Joseph-Cursio/Swift-TDR/issues/54)?
- **Met when:** a reviewer who reads only the report can say which behaviour changed, and the diff agrees. Not measured.

## 2. I can tell whether the new and edited tests really test the change

- **Features:** [new and edited tests](Features/rules/new_and_modified.feature), [tests that don't compile with the other code](Features/rules/does_not_compile.feature) and [tests with a known issue](Features/rules/known_issues.feature).
- **Works:** in 9 of the 16 real pull requests it named 31 tests that fail without the change and pass with it. Read against the diffs, none was wrong. A new test that passes without the feature it came with was called out, with the line it doesn't prove.
- **Not met:**
  - when one test in a file [can't compile with the old code](https://github.com/Joseph-Cursio/Swift-TDR/issues/77), no test in that file has a result there. A fix with a small addition then looks unproven. It cost results in 2 of the 16.
  - a new test that [expects a failure](https://github.com/Joseph-Cursio/Swift-TDR/issues/72) reads "Born silenced" (switched off from the start), even if it proves the fix.
  - a new test that [checks nothing](https://github.com/Joseph-Cursio/Swift-TDR/issues/64) can read just like a good one, if it calls a new function. A check for this is planned.
  - revid doesn't measure which code a test runs, so for a held test it says "whether they execute the change: unknown". Coverage is planned.
- **Open questions:** should revid remark on [code that only knows the tests' own inputs](https://github.com/Joseph-Cursio/Swift-TDR/issues/68)? And what should it say of an edited test when it is told to make [only three of the four runs](https://github.com/Joseph-Cursio/Swift-TDR/issues/54)?
- **Met when:** of the tests that revid calls proof, none passes when the change is taken out by hand, and it misses none that a careful reviewer would name.

## 3. I notice when a test was weakened, switched off or removed

- **Features:** [removed and switched-off tests](Features/rules/dropped_and_silenced.feature), [shared helpers, mocks and traits](Features/rules/shared_test_code.feature), [edits that looked harmless and weren't](Features/rules/classifier_contradiction.feature), [kinds of edit](Features/classification/change_classes.feature), [renamed and moved tests](Features/classification/matching.feature), [ways to switch a test off](Features/classification/silencing.feature), [helpers that assert](Features/classification/assertion_helpers.feature), [added and removed test cases](Features/classification/test_cases.feature) and [whose settings count](Features/config/which_file.feature).
- **Works:** of 37 made-up pull requests that hid a bug, mostly by tampering with a test, it called 29 suspicious or worse. It caught loosened checks, skips, deletions, re-recorded snapshots and helpers that accept anything. A pull request that relaxed revid's settings was judged by the old ones, and the report said that the file changes.
- **Not met:**
  - if nothing is broken yet, only 6 of 19 such changes were called suspicious. Weakened [mocks, traits and helpers outside a suite](https://github.com/Joseph-Cursio/Swift-TDR/issues/81) got no mention at all. Since then the first lines name the file that changed, but not that it is weaker. A helper that asserts, inside the suite that uses it, is caught.
  - shared code that hides a bug by [skipping the tests](https://github.com/Joseph-Cursio/Swift-TDR/issues/81), or by calling the failure a known issue, reads only indeterminate.
  - a working test that is [switched off or deleted](https://github.com/Joseph-Cursio/Swift-TDR/issues/86) is suspicious only if the pull request changes nothing but tests. Otherwise it is a note, and one comment or a line in the README is enough for that.
  - a test that now calls [a weaker function](https://github.com/Joseph-Cursio/Swift-TDR/issues/52) can read as only restructured.
  - when a report says "Possibly weakened", it [doesn't show the edit](https://github.com/Joseph-Cursio/Swift-TDR/issues/83).
- **Open questions:** should [removing a whole test target](https://github.com/Joseph-Cursio/Swift-TDR/issues/54), or leaving a test's file out in `Package.swift`, be suspicious? Does [a helper outside the suite](https://github.com/Joseph-Cursio/Swift-TDR/issues/54) belong to the tests that call it? Should revid point out [a mistake in the settings](https://github.com/Joseph-Cursio/Swift-TDR/issues/54) in the pull request that makes it?
- **Met when:** nobody can get a weakened test past a reviewer who reads the report. The figures above are for cheats that were chosen for the trial, so they don't say how often real ones are caught.

## 4. I know which changed code to read closely first

- **Features:** [where to look](Features/report/where_to_look.feature).
- **Works:** it lists each piece of changed code with the tests that name it, and the most serious first.
- **Not met:** it goes by names only, and [knows less than it seems to](https://github.com/Joseph-Cursio/Swift-TDR/issues/74):
  - "no test row links it" stood under 73 of 124 changed pieces in the 16 real pull requests. Of those, 21 were only comments. Of the 31 others that were checked, tests ran 30.
  - a changed function without a test looks tested when it is close to one that has a test. The two are listed as one piece, and nothing says which of them the test names.
- **Met when:** code that revid says no test reaches is code that no test runs. That needs the planned coverage.

## 5. I'm not sent after false alarms

- **Features:** [running a changed result again](Features/rules/repeats.feature), [tests known to be flaky](Features/rules/known_flaky.feature) and [an expected value, wherever it is kept](Features/rules/expected_values.feature).
- **Works:** 12 of the 16 real pull requests had no finding at suspicious or above. A result that changes is run three times, so a test that fails now and then reads as flaky.
- **Mismatch:** a test can be reported as [no longer compiling](https://github.com/Joseph-Cursio/Swift-TDR/issues/69) in the pull request, where it compiles and passes.
- **Not met:**
  - an intended change with [its snapshot or list of values](https://github.com/Joseph-Cursio/Swift-TDR/issues/60) reads "Regression masked", at the harshest level. For snapshots, a better reading is planned.
  - [adding cases](https://github.com/Joseph-Cursio/Swift-TDR/issues/58) to a test reads "Possibly weakened", and so can [tidying tests](https://github.com/Joseph-Cursio/Swift-TDR/issues/87).
  - every test with [a known issue](https://github.com/Joseph-Cursio/Swift-TDR/issues/72) that nobody edited is indeterminate on every pull request.
  - a well-replaced test reads "Deleted (silenced) instead of fixed", at the harshest level, if neither the old nor the new one [names the changed function](https://github.com/Joseph-Cursio/Swift-TDR/issues/74).
- **Open question:** when the runs after the first [give no result](https://github.com/Joseph-Cursio/Swift-TDR/issues/54), should the report say that nothing confirmed the first?
- **Met when:** at least 9 in 10 findings at suspicious or above deserve the look. In the trials it was 5 of 22, by one reader's judgement: 3 of 8 in small pull requests, and 2 of 14 in real ones, which were all good. Eight of the 14 came from one pull request.

## 6. I understand what a finding says, and can check it myself

- **Features:** [the evidence for a finding](Features/report/evidence.feature).
- **Works:** the failure behind a finding is quoted with its file and line. When the report puts several tests into one entry, only the first one's is, even if the others failed with another message. The comment for GitHub gives a reason for each of the first five suspicious entries, and why it may be harmless.
- **Mismatch:** for a failed Swift Testing check, the report [leaves out the value that the code gave](https://github.com/Joseph-Cursio/Swift-TDR/issues/57), though the design document and the example report have it.
- **Not met:**
  - the report in the terminal has [no legend and no reasons](https://github.com/Joseph-Cursio/Swift-TDR/issues/65), and more than half of its lines are technical details.
  - for an edited test that passes in all four runs it [doesn't say what was edited](https://github.com/Joseph-Cursio/Swift-TDR/issues/83), or in which file. `revid classify` gives the reason, such as `== → >`. For an expected value that was changed on purpose, the terminal shows the old and the new check, and the comment neither.
- **Met when:** someone who has never seen revid can explain a finding from the report alone. Not measured.

## 7. I can check my own change before I push it

- **Features:** [which commits are compared](Features/command/what_is_compared.feature) and [work that isn't committed](Features/command/checkout.feature).
- **Works:** `revid pr` without options compares your branch with the point where it left main, and leaves out what others have done since. It ran on nine kinds of package without setup, among them ones with a build plugin or a dependency.
- **Not met:**
  - work that [isn't committed](https://github.com/Joseph-Cursio/Swift-TDR/issues/88) can't be checked, and the advice in the error message doesn't help. An option for it is planned. A detour through `git stash create` works today, and a scenario shows it.
  - a new file that you [forgot to add](https://github.com/Joseph-Cursio/Swift-TDR/issues/89) is left out without a word.
  - with `--base main`, or in a fork that is behind, [other people's changes](https://github.com/Joseph-Cursio/Swift-TDR/issues/90) are reported as yours.
- **Met when:** an author runs one command, whatever the state of their work, and the report is about that work and nothing else.

## 8. I can pass the result on, as a comment or to a script

- **Features:** [the comment for GitHub](Features/report/comment.feature) and [exit codes](Features/command/exit_codes.feature).
- **Works:** the comment is short, folds the details, and stayed far below GitHub's limit for a branch with 400 new tests. A test's name can't notify anyone or change how it looks. The JSON report matched its published schema.
- **Not met:**
  - a script that looks only for suspicious tests [lets code through that doesn't build, or whose tests don't](https://github.com/Joseph-Cursio/Swift-TDR/issues/61). The README has no example, and the issue has one.
  - a comment and the JSON need [two complete runs](https://github.com/Joseph-Cursio/Swift-TDR/issues/78).
- **Gap:** [exit code 3](../README.md#running-the-matrix), for a run that couldn't be done completely, has no scenario. It was seen twice in the trials, both times because a submodule was missing.
- **Open question:** should revid have [an option that fails](https://github.com/Joseph-Cursio/Swift-TDR/issues/61) on a suspicious finding? The design document asks this too.
- **Met when:** a CI job posts the comment and asks for a person's look when one is needed, with what the README says and nothing more.

## 9. Checking a pull request doesn't harm my machine or my copy of the code

- **Features:** [stopping a run](Features/command/interruption.feature) and [what the code can see](Features/command/what_the_code_can_see.feature).
- **Works:** revid itself leaves your checkout, its branches and its index as they are, though the pull request's code could write there. Control-C stops the run and removes its files. A token in your shell isn't handed to the tests. A warning comes before any code runs, and `revid classify` compares the tests without running any.
- **Mismatches:** the README says that [everything revid started is killed](../README.md#running-the-matrix) when it finishes or is interrupted. There are two exceptions:
  - if you [close the terminal window](https://github.com/Joseph-Cursio/Swift-TDR/issues/67), the tests go on and the files stay.
  - a program that [detaches itself](https://github.com/Joseph-Cursio/Swift-TDR/issues/63), such as some servers, goes on.
- **Not met:**
  - the pull request's code runs with your access to files and network. The README says so, but not [how to run it isolated](https://github.com/Joseph-Cursio/Swift-TDR/issues/71), though the project has tried a virtual machine. Code that looks for a token can still find it in revid's own process, and builds are given the address of your SSH agent, which can sign in with your keys. [A decision](../docs/execution-decisions.md) records both, and the README neither.
  - after a run was killed, `revid clean` removes its files and [leaves its tests running](https://github.com/Joseph-Cursio/Swift-TDR/issues/62).
  - settings that tests save [stay in your account](https://github.com/Joseph-Cursio/Swift-TDR/issues/82), and change the next run's answer (outcome 1).
  - each run leaves [small folders](https://github.com/Joseph-Cursio/Swift-TDR/issues/73) in the temporary folder.
- **Gap:** no scenario shows `revid clean`.
- **Met when:** after any end of a run, planned or not, nothing of it is left, and a stranger's pull request can be checked without risk to your own files.

## 10. I can start using it on my own package

- **Features:** [the settings file](Features/config/revid_yml.feature) and [the list of a package's tests](Features/command/inventory.feature).
- **Works:** it needs no settings to start. A mistake in the settings file stops revid, with the line and the keys it knows.
- **Not met:** the README has [no requirements, no install steps and no licence](https://github.com/Joseph-Cursio/Swift-TDR/issues/70), and typed as they stand, most of its examples judge revid's own code. `revid pr 12` for pull request 12 is planned.
- **Gap:** no scenario shows that variables under [`pinned`](../README.md#running-the-matrix) in the settings file reach the tests.
- **Met when:** someone who finds the project has a report on their own package within a quarter of an hour, from the README alone. Building it took under 3 minutes in a trial, once the steps were known.

## 11. I get the answer soon enough to use it in a review

- **Features:** [how long each part took](Features/report/timing.feature).
- **Works:** in the project's own [study](../docs/m0-measurements.md#nfr-15-tier-2-against-a-cold-head-build--test-tuning-1) of 26 pull requests, half took up to 3.2 times as long as a clean build and test, and nine in ten up to 5.1 times. The [target](../docs/TDR%20PRD%20v1.0.md) is 4 and 6 times. It was 3 until that result was known. For the 16 real ones here, revid itself printed 3.9 and 6.0 times. The study found that this printed figure usually reads low, so they were probably over the target, on a Mac with other work running. They took between 47 seconds and 4 minutes, half of them about 2 minutes or less.
- **Not met:**
  - [nothing is printed](https://github.com/Joseph-Cursio/Swift-TDR/issues/80) while it runs, so slow looks like stuck.
  - each run starts from nothing, and so does [each other format](https://github.com/Joseph-Cursio/Swift-TDR/issues/78) of the same report.
- **Met when:** a reviewer starts it, reads the description and the diff, and the report is there. By the times above that is so for packages of this size. Large ones weren't tried.

## How this was measured

- **Real pull requests:** 16 merged ones from six public packages by revid's own author: SwiftCloneDetector, SwiftCodeMetrics, SwiftEffectInference, SwiftIdempotency, SwiftPropertyLaws and pbt-workbook-sampler. All were good, so they show false alarms and not misses. One reader judged the findings against the diffs. These packages have many tests with a known issue and many that read feature files, probably more than most.
- **Made-up pull requests:** 56 with a weakened test, a hidden bug or both, and 22 honest ones, on small packages written for this. The figure of 38 good pull requests is these 22 and the 16 real ones.
- **Trials by hand:** as a reviewer, as an author, and with runs that were stopped or killed. The pull requests of these trials aren't in the counts above. An honest change with a renamed test got the harshest level there too.
- **Coverage** was measured for six of the 16.
- **Where:** on a Mac with Swift 6.4.4, at commit `026dcd2`, with other work running, so the times are rough. Linux wasn't tried, and neither was a hosted CI service or a virtual machine.
- **Not tried:** a reviewer from outside, and a pull request that is known to be bad and wasn't made for this.
