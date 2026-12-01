# Hybrid probe captures (Swift 6.4)

Build logs captured by the M0 probe of compile repair (SW-11, EX-4) with
`swift build --build-tests > LOG 2>&1` on Swift 6.4 (default `swiftbuild` build system). The
probe package's path is replaced with `/private/tmp/revid-hybrid-probe/pkg`.

- `10-three-files.log`: three test files with errors; one build reports only some of them.
- `31-macro-cases-sb.log`: errors in `@Test` arguments and `#expect` (located at the real file).
- `64-nested-sb-color.log`: colour output with `macro expansion #require:2:3: error:` lines and
  the `expanded code originates here` notes that locate them.
- `link-sb-round1.log`: a link failure after a round of exclusions (stale objects).

`SwiftBuildLogParserTests` reads them; decisions E24–E33 in `docs/execution-decisions.md`.
