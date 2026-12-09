# Keychain under revid's fresh home (E109)

Why searlsco/splint #32's `CredentialTests` read TIMEOUT under `revid pr` in the NFR-15 study, and the
check of E109's fix. Everything runs in the Tart VM (`vm.sh`): the scripts build and test splint, which
is third-party code. Guest: macOS 27.0 26A428, Xcode 27.0, Swift 6.4, 6 CPUs, run without graphics, so a
dialog could never be answered. Run on 2026-12-09.

```bash
Probes/EnvProbe/Keychain/vm.sh <stage> variants.sh       # <stage>/in holds the script (see vm.sh)
Probes/EnvProbe/Keychain/vm.sh <stage> preferences.sh    # also item.swift
Probes/EnvProbe/Keychain/vm.sh <stage> cost.sh
Probes/EnvProbe/Keychain/vm.sh <stage> round2.sh <revid commit>   # also revid.bundle, guest.sh, sample.tsv
```

splint's `CredentialTests` call `SecItemAdd` / `SecItemCopyMatching` / `SecItemDelete` on the file-based
keychain, with no interaction flag, and delete their own items.

## `variants.sh`: one difference at a time

splint's head (`7c75277`) built once; then `swift test --skip-build --disable-xctest --filter
CredentialTests` under each environment, capped at 60 s (status 124: the cap; the cap's SIGKILL grace
makes it 65 s). revid's environment is `SwiftDeterminismControls.testEnvironment` rebuilt with `env -i`;
a new session is `POSIX::setsid` in perl.

| Variant | Status | Seconds |
|---|---|---|
| 1 plain | 0, 10 tests pass | 2.6 |
| 2 only `HOME` redirected | 124 | 65.3 |
| 3 only `CFFIXED_USER_HOME` redirected | 0 | 1.2 |
| 4 `HOME` and `CFFIXED_USER_HOME` redirected | 124 | 65.3 |
| 5 revid's stripped environment, the real home | 0 | 1.2 |
| 6 a new session | 0 | 1.1 |
| 7 revid's whole environment, new session | 124 | 65.3 |
| 8 as 7 without `CFFIXED_USER_HOME` | 124 | 65.4 |
| 9 as 7, with a keychain of its own made the home's default (`Library/Preferences` created first) | 0 | 1.1 |

So `HOME` is the cause. The account's search list and default keychain were the same before and after.

## `preferences.sh`: what makes the default stick

The first version of the fix ran the five `security` commands without creating `Library/Preferences`;
splint still took 1,082 s under `revid pr`. In fresh homes, under revid's environment:

| Setup | Files in the home's `Library` | Default keychain | `SecItemAdd` (`item.swift`, 20 s alarm) |
|---|---|---|---|
| (c) `Library/Preferences` made first, then `list-keychains` / `default-keychain -d user -s` | the keychain and `Preferences/com.apple.security.plist` | the home's keychain | 0 |
| (a) a keychain named `login.keychain-db`, nothing else | the keychain | the home's keychain | 0, but `unlock-keychain -p ""` reported a wrong passphrase |
| (d) as (c) without `Library/Preferences` | the keychain only | "A default keychain could not be found" | blocked until the alarm |

The commands in (d) exit 0. No account preference named the probe's paths afterwards.

## `cost.sh`

Twenty setups (three directories and five `security` commands each) took 1.58 s: about 80 ms per test process.

## `round2.sh`: E109's revid

On the fixed revid, in the guest. Its setup commands and directories are as committed; a later review
changed only the wording of a failed setup's warning, which phase reports it, and where its time is
booked (E94), none of which this run exercised. Only the test's path check changed besides.
- `TestKeychainTests`: the script's own run failed one check, which compared `list-keychains`' output
  with the temporary home's `/var/...` path where `security` prints `/private/var/...`. With that check
  fixed, run by hand with `SwiftArmPartsTests` and `LocaleProbeTests`: 19 tests pass.
- The script's own shell check of a redirected `SecItemAdd` sets its keychain up without
  `Library/Preferences`, as (d), and blocks until its alarm, as (d) did.
- An item added to the login keychain plainly (`SecItemAdd` 0) reads -25300 (not found) under the
  redirect and 0 plainly; it was deleted afterwards.
- splint #32 under the NFR-15 study's protocol (`guest.sh`, one line, revid first): `revid pr` 57.4 s,
  reference build 10.5 s and test 1.2 s, so 4.91× (was 1,032 s, 91×). Each pure arm's tests took about
  2 s, with no EX-9 rerun and no EX-5 repeat.
