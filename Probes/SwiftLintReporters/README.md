# SwiftLintReporters: does SwiftLint have a SARIF reporter (SW-28)?

It does, but revid should read the JSON reporter: SARIF adds nothing TK-4 or TK-5 can use. The answer and what an
adapter must do are in [../../docs/m0-measurements.md](../../docs/m0-measurements.md), "SwiftLint's SARIF reporter".

```bash
python3 -I Probes/SwiftLintReporters/probe.py > Probes/SwiftLintReporters/results/$(swiftlint version).txt
```

The probe lints a small tree in a temporary folder and compares the two reporters. It runs only SwiftLint, and two
runs print the same bytes. Rerun it when the pinned version changes.
