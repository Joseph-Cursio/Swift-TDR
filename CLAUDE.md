# CLAUDE.md

The product spec is `docs/TDR PRD v1.0.md` (~1,660 lines). Grep it by requirement ID
(`IN-`, `ID-`, `CL-`, `EX-`, `NO-`, `FI-`, `SW-`, …) rather than reading it whole.
Section map: §6 concepts, §7 behavior-matrix requirements and rule table (§7.7),
§9 reporting, §11 profile contract, §12 Swift profile, §16 roadmap, Appendix A golden fixture.

## Conventions

- Cite the requirement ID in doc comments where code implements one (e.g. `/// SW-13: ...`).
  This is what the M0 doc-lint will check against.
- `RevidCore` stays language-neutral: nothing Swift-specific (SwiftSyntax, SwiftPM, XCTest)
  goes there. Swift mechanisms live in `RevidSwiftProfile`.
- Outputs must be byte-identical across runs (NFR-1): sort anything that comes from a
  `Set` or `Dictionary` before encoding or printing.
- No bill-of-health wording in any output string (FI-9). `DenyList` enforces it; run new
  templates through it in tests.
- Swift 6 language mode, nonisolated by default. Tests use Swift Testing, not XCTest.
- SwiftLint uses the shared config at `../SwiftLintConfig/.swiftlint.yml`; keep `swiftlint lint`
  at zero warnings. `file_types_order` wants supporting types before the main type, so one
  type per file is simplest.

## Commands

```bash
swift build
swift test
swiftlint lint
swift run revid inventory --package-path <pkg>
```
