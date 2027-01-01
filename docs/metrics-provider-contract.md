# Contract with the metrics tool (SW-30, OQ-15)

Status: **draft, for the owner to accept**. Nothing in TD-Review reads it yet; the provider is M2 (§16).

TD-Review gives the tool a tree and a list of files, once for each side. The tool writes one JSON file with the cyclomatic and
cognitive complexity of every function in them. TD-Review matches the functions, computes the deltas and decides what to show.

**SwiftCodeMetrics can already fill it, with small workarounds.** A short trial over the library produced the committed example, including
Appendix A.1's figures for `formatAmount(_:)`: cyclomatic 4 → 11, cognitive 3 → 14.

**Three decisions are the owner's:** which program hosts it, whether both complexity measures from SwiftLint and this tool
are shown (OQ-16), and whether the display threshold stays at 1. Recommendations are under
[Still to decide](#still-to-decide).

## The call

```text
<tool> --tree <directory> --request <file> --output <file>
```

- **One run per side** (NFR-20). `--tree` is that side's exported tree. The tool reads only the files the request lists
  and writes only `--output`: no network, no cache, and no configuration taken from the tree, since a PR could change it
  (TK-3, TK-15).
- **The request** lists `{path, module}` for each file, because the tool cannot tell a file's module. For a PR it holds the
  Swift production files that changed, which is what TK-5's default scope needs. Each side lists only its own files, at its
  own paths: an added file is in the head's request alone, and a renamed one is in both, under each name.
- **Exit 0** means the output is complete. Any other status, a timeout or an output that does not match the schema is
  `provider: failed (reason)`, with the first line of standard error as the reason. The matrix is unaffected (TK-11).
- **A file the tool cannot read** is an entry in `files` with status `failed`, not a failed run. Every requested file has
  an entry.

Schemas: [request](schema/metrics-provider-request.schema.json), [output](schema/metrics-provider-output.schema.json).

## What the tool writes

| Field | Meaning |
|---|---|
| `format` | 1. An unknown format is refused |
| `provider`, `provider_version` | Must be equal on both sides, or the delta is refused (§8.2) |
| `definition_version` | Names the counting rules. It changes whenever unchanged code can score differently |
| `side` | `base` or `head`, copied from the request |
| `files[]` | `path`, `status` (`read` / `failed`), `message` |
| `functions[].module`, `file` | Copied from the request |
| `functions[].symbol` | Enclosing types, then the name with argument labels: `Formatter.formatAmount(_:)`. An accessor adds its kind (`Basket.total.get`). A nested function follows the function it is in (`Basket.steps(_:).step(_:)`) |
| `functions[].key` | The tool's own identity, which tells overloads apart and is unique within a side. TD-Review only tests it for equality |
| `functions[].positional_key` | True when only position tells the key from another: two local functions of one signature in one function |
| `functions[].kind` | `function`, `initializer`, `deinitializer`, `accessor`, `computed_getter`, `subscript_getter` |
| `functions[].range` | The declaration without comments; for a `computed_getter`, only its braces. Lines and columns from 1, columns in UTF-8 bytes. The end is the last character itself, where SARIF's is one past it |
| `functions[].cyclomatic` | McCabe: decisions + 1, so never below 1. What counts as a decision is below |
| `functions[].cognitive` | SonarSource cognitive complexity, from 0, with the deviations below |
| `functions[].has_syntax_errors` | The parser recovered inside this function, so its scores are unreliable |

- **Order.** `files` by path; `functions` by file, start line, start column, key. The same request gives the same bytes
  (NFR-1).
- **Every function with a body has a record,** nested ones included, however low its scores.
- **Two kinds of SwiftCodeMetrics record are left out.** A property initialiser has one only when it scores above zero, so
  it would read as a new or removed function. Top-level code is not a function, so a change to the statements of a
  `main.swift` gets no delta.
- **The tool does not judge.** It sends no threshold, severity or rating, and no combined score (TK-10).

TD-Review turns each record into two §8.2 items of kind `metric`, with `metric_id` `cyclomatic` and `cognitive`.

### What is counted

`complexity-1` is defined by SwiftCodeMetrics' `Docs/Spec.md`: section 3 for cognitive complexity, sections 4.1 and 4.2
for decisions. The choices that most affect a score:

- Beside each `if`, `guard`, loop and `catch`, these are decisions: `&&`, `||`, `??`, a ternary, each condition after the
  first in a condition list, and a `where` clause. A `switch` counts its arms less one.
- A nested function is scored on its own and not in the function around it. SonarSource's definition folds it in.
- A closure counts towards the function around it.

A tool with other rules needs another `definition_version`, and will not reproduce the example's scores.

## How TD-Review matches functions

Each step takes the functions that the steps before it left, and pairs two only when each is the other's sole candidate:

1. **The same `key`,** unless `positional_key` is true on either side. Adding a local function above another of the same
   signature moves the second one's key, so such a key does not identify a function.
2. **The same kind and an identical normalised body.** This is a rename, as TK-5's acceptance asks. TD-Review reads the body
   itself from `range`, so the tool sends no hash. It comes before step 3 because a new overload can take a renamed
   function's old name.
3. **The same module and symbol.** This is SW-5's key, and it keeps a function whose signature and body both changed:
   `scaled(by: Int)` → `scaled(by: Double)`. Where several functions share the two, the file decides, mapped through git's
   renames (SW-5a).

A function that is still left is removed or new. If a step found several candidates for it, those functions
also carry a "possible split" link, as ID-5 asks; they are never merged. Two cases give no delta at all, and the report says so:

- **Syntax errors** in the function on either side.
- **A failed file:** a function of a file that failed on the other side. Otherwise every function in that file would read
  as new or removed.

Two pairings can be wrong, and the report cannot tell:

- **Step 2, for very short bodies.** A function's signature and body both change, and a new function happens to have its old
  body. The two are paired as a rename.
- **Step 3, when a renamed function was also edited** and a new overload took its old name. The old function is paired with
  the overload, and the renamed one reads as new. Until SW-18's similarity measure ships (M3), nothing links the two.

## Example

[`docs/conformance/metrics-provider/`](conformance/metrics-provider) holds two small trees, their requests and the expected
outputs. A provider meets this contract when it reproduces `base.json` and `head.json` except for `provider`,
`provider_version` and the spelling of `key`, which must still be unique within a side and equal on both sides for the
functions matched by key below. The deltas TD-Review should then show:

| Function | Cyclomatic | Cognitive | Matched by |
|---|---|---|---|
| `Formatter.formatAmount(_:)` | 4 → 11 (+7) | 3 → 14 (+11) | key |
| `Formatter.render(_:)`, taking a `Double` | 2 → 3 (+1) | 1 → 2 (+1) | key |
| `Money.formatted(locale:)` | 6 → 4 (−2) | 5 → 3 (−2) | key |
| `Basket.total.get` | 1 → 2 (+1) | 0 → 1 (+1) | key |
| `Formatter.pad(_:)` → `padded(_:)` | unchanged | unchanged | body: renamed |
| `Basket.label(_:)` → `labelled(_:)` | unchanged | unchanged | body: renamed, and a new overload took its name |
| `Basket.steps(_:).step(_:)`, the longer one | unchanged | unchanged | body: its key is positional |
| `Basket.adds(_:)`, both overloads | unchanged | unchanged | body: their signatures changed |
| `Money.scaled(by:)` | unchanged | unchanged | symbol: its signature and body changed |
| `Money.zero()`, `rate(of:)`, `Basket.label(_:)` taking a `String`, the shorter `step(_:)` | new | new | none |

The other six functions are matched by key and unchanged.

## Still to decide

1. **Which program hosts it.** Recommended: a subcommand of `swiftstats`, which already links SwiftCodeMetrics and has a
   command line. The library has none. The alternative is a small separate tool, with less to install in a sandbox.
2. **OQ-16: SwiftLint's `cyclomatic_complexity` overlaps this.** Recommended: show both, each under its own instrument, and
   mention in the configuration guide that the SwiftLint rule can be disabled. They count differently: SwiftLint starts at
   0 and scores only `func` and `init`. Dropping one silently would hide a violation the project chose to enforce.
3. **The display threshold.** Recommended: keep TK-5's |Δ| ≥ 1, in TD-Review's configuration, until M2's pilot shows how many
   lines it adds.

## What the trial showed

`Probes/MetricsProvider` is the trial, run on SwiftCodeMetrics 0.3.2. Three things to know for the real one:

- **Pass paths relative to the tree.** The library writes the path it is given into a private function's key. An absolute
  path would make every private function's key differ between the two trees.
- **The library has no field for the enclosing type.** The trial takes it from the text of `key` before the first `::`,
  which gives a wrong `symbol` in three cases: a member of a type declared inside a function loses that type's name; a
  member of a type inside a macro such as `#Preview` gets the file's path; and a function inside a stored property's
  closure is named after the property only when the initialiser scores above zero. The key usually matches first, so the
  effect is small. A public field in the library would remove the workaround.
- **`positional_key` is also worked out from the key's text,** from the `#2` the library adds to a repeated key.

Not tested: a large package, running time, and behaviour in the sandbox.
