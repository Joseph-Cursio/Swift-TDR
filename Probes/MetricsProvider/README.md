# MetricsProvider: can SwiftCodeMetrics fill the draft contract (OQ-15, SW-30)?

It can. The contract is [../../docs/metrics-provider-contract.md](../../docs/metrics-provider-contract.md); this package is a
trial of it, not the provider. It needs a checkout of `github.com/Joseph-Cursio/SwiftCodeMetrics` beside this repository;
the committed outputs came from commit `8ceea44`, library version 0.3.2.

```bash
swift build --package-path Probes/MetricsProvider
```

```bash
for side in base head; do Probes/MetricsProvider/.build/debug/MetricsProvider --tree docs/conformance/metrics-provider/$side --request docs/conformance/metrics-provider/$side-request.json --output docs/conformance/metrics-provider/$side.json; done
```

This package is not part of the root package and is not linted. `MetricsProviderContractTests` checks the committed
outputs against the schemas without running it.
