# Review Evidence (`revid`)

Test-Driven Review (TDR): use the tests, and how their outcomes moved between
old and new code, to decide where a review looks, as far as the tests deserve
that trust. The spec is [docs/TDR PRD v1.0.md](docs/TDR%20PRD%20v1.0.md).
"Review Evidence" and `revid` are placeholder names (PRD §15.3, OQ-1).

## Layout

| Target | Role | PRD |
|---|---|---|
| `RevidCore` | Language-neutral model: outcomes, change classes, arms and tiers, verdict levels, test identity, the FI-9 deny-list | §6, §7, §9 |
| `RevidSwiftProfile` | The Swift profile: runner-ID parsing and the SwiftSyntax test inventory | §11, §12 |
| `revid` | The CLI | §9 |

## Build and test

```bash
swift build
swift test
swiftlint lint
```

## Try it

```bash
swift run revid inventory --package-path ../SomePackage
swift run revid inventory --format json
```

`inventory` lists the tests a SwiftPM package declares, with their location-free keys
(ID-2), body hashes (SW-13), traits, and collision flags (ID-3). No arm is built or run yet.
