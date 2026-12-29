# EnvProbe: what a test process sees under revid

Two tests, one per channel (Swift Testing and XCTest), each writing one JSON report of what its
test process sees: `Locale.current` and how a number and a date format, `TimeZone.current`,
`NSHomeDirectory()`, `NSTemporaryDirectory()`, where a `UserDefaults(suiteName:)` write lands,
`SecKeychainCopyDefault` and the search list, and a `SecItemAdd` / `SecItemCopyMatching` /
`SecItemDelete` round trip of a dummy generic password (`revid-m0-probe-<UUID>`) in the
file-based and the data-protection keychain. Each report checks that its Keychain item and its
preferences suite are gone afterwards. Keychain user interaction is turned off in the process,
so no call can raise a dialog; a call that would need one fails with -25308 instead.

```bash
./run.sh                      # REVID_BIN=... for another revid binary; ENV_PROBE_WORK=... for the work directory
```

`run.sh` copies the package to a work directory, builds it, and runs it:

1. directly and under revid's test environment (`SwiftDeterminismControls.testEnvironment`: only
   `PATH`, `DEVELOPER_DIR`, `TOOLCHAINS`, `SDKROOT`, `USER`, `LOGNAME` pass through; fresh `HOME`,
   `CFFIXED_USER_HOME` and `TMPDIR`; `SWIFT_DETERMINISTIC_HASHING=1`, `TZ=UTC`,
   `LC_ALL=en_US_POSIX`, revid's pin until E105, which pins `C`; macOS's C library reads both as "C"),
   on both channels as revid invokes them;
2. under revid's environment with `AppleLocale = en_US_POSIX` in the redirected home's
   `.GlobalPreferences.plist` (§12.6's "per-arm home's global defaults");
3. through each launch-argument route to `AppleLocale` under revid's environment (`routes.txt`);
4. through the real `revid pr` on a two-commit repository whose head modifies the Swift Testing
   test, so every arm runs (`revid-pr.*`);
5. the fingerprint's locale (E102): the `revid pr` header's locale line, what `revid locale-probe`
   writes under revid's environment, and how many of the `revid pr` test processes read the same
   `Locale.current` (`fingerprint.txt`).

It writes `Captures/swift-<toolchain>/`: each process's report (`<case>.<framework>.json`), each
case's console, `routes.txt`, `fingerprint.txt`, and `summary.txt`, the table over every report.
Paths are scrubbed (`<home>`, `<work>`, `<darwin-user-dir>`, `<host>`, `<user>`). When xctest
rejects an argument it prints its whole environment; every line of that dump except the variables
revid sets reads `<environment line removed>`, because the account's `PATH` lists what is installed
under its home. The script fails if a `/Users/` path, the account name or a home-based search-path
entry is left. 16 per-process reports are written: 2 direct, 2 under revid's environment, 1 with
the redirected home's global defaults, 8 from `revid pr` and 3 from the routes.

This package is not part of the root package and is not linted.

## The M0 [U] items it answers (§16 M0, §12.6, EX-10)

- **Effective locale.** Under revid `Locale.current` stays the account's AppleLocale (here
  `en_US`): it does not follow `LC_ALL`, and AppleLocale in the redirected home's global
  preferences changes nothing (cfprefsd reads the account's own). `TZ=UTC` is honoured, spelled
  `GMT`.
- **Pinning AppleLocale.** `swift test … -- -AppleLocale en_US_POSIX` is rejected (exit 64).
  Running `swiftpm-testing-helper` directly with SwiftPM's arguments and `-AppleLocale
  en_US_POSIX` appended gives `en_US_POSIX` on Swift Testing, event stream and `--filter`
  included; placed before `--test-bundle-path` it runs no test and exits 0. `xcrun xctest -XCTest
  <selector> -AppleLocale en_US_POSIX <bundle>` gives `en_US_POSIX` on XCTest, and `-XCTest All`
  on a Swift Testing bundle runs its Swift Testing tests with it too; without `-XCTest` the
  argument is rejected.
- **Home redirect.** `NSHomeDirectory()` follows `HOME`; `NSTemporaryDirectory()` does not
  follow `TMPDIR` (E15); a `UserDefaults(suiteName:)` write lands in the account's own
  `~/Library/Preferences`.
- **Keychain under the redirect (writes only, interaction off).** `SecKeychainCopyDefault` gives
  -25307 and the search list holds only the System keychain. With user interaction turned off for
  the process, `SecItemAdd` of a generic password fails with -25308 ("User interaction is not
  allowed"), so in this condition no item reached the login keychain. Directly, the same item
  lands in the login keychain and is deleted. The data-protection keychain refuses an unsigned test
  process (-34018) either way. Not probed: whether an item already in the login keychain can still
  be read under the redirect (each case only looks up the item it just tried to add), and what a
  normal test process, with interaction allowed, gets from `SecItemAdd` (possibly a dialog). The
  §12.6 Keychain question therefore stayed open here; both cases were measured later in `Keychain/`
  (a login item reads -25300 under the redirect; with interaction allowed `SecItemAdd` blocks), and E109
  gives each home a keychain of its own. This is not NFR-10's macOS isolation mechanism
  (measured since: `docs/m0-measurements.md`, "macOS isolation"). The process never turns interaction back on; that is a process-wide setting
  and ends with the process.
- **Fingerprint (at 227c27c; fixed by E102).** revid's header said "AppleLocale not set" because
  its `defaults read -g` ran with a home directory that did not exist; the test processes, whose
  homes exist, saw the account's `en_US` (`defaults.txt`, at that commit). Creating that home would
  have made `defaults read -g` report `en_US`, but that is still the global-domain variable, not the
  effective `Locale.current` (which also follows AppleLanguages and, on the helper routes, the
  argument domain). §12.6 and EX-10 ask for the effective locale: the fingerprint had to run a small
  probe launched exactly as the test runner is and record its `Locale.current`. Since E102 the fingerprint
  records the `Locale.current` of `revid locale-probe` run once per run in the tests' environment, plus
  the runners' own preference domains (`fingerprint.txt`; the pre-fix `defaults.txt` is at commit
  227c27c).

`Keychain/` is a later follow-up, run only in the Tart VM: why searlsco/splint #32's Keychain tests read
TIMEOUT under revid, and the check of E109's fix (its README).
