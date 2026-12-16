# Draft: new issue for swiftlang/swift-corelibs-xctest

**Title:** Assertion failures in `class func setUp()` / `tearDown()` are silently dropped; Apple's XCTest reports them and fails the run

## Description

An assertion that fails in `override class func setUp()` or `override class func tearDown()` leaves no trace: no console line, no failure count, exit status 0. Apple's XCTest reports the same failure and fails the run. So a test class whose shared setup is broken is red on macOS and green on Linux.

I can see this is documented rather than accidental. The comment on `XCTAssert` says failures outside a test method "will *not* be reported as failures", and `_XCTEvaluateAssertion` says such a failure is dropped "since there is currently no affordance for recording it". I could not find an issue tracking it, and the difference from Apple's XCTest is easy to miss because nothing is printed.

## Steps to reproduce

`Package.swift`:

```swift
// swift-tools-version:6.0
import PackageDescription
let package = Package(name: "Repro", targets: [.testTarget(name: "ReproTests")])
```

`Tests/ReproTests/ReproTests.swift`:

```swift
import XCTest

final class ReproTests: XCTestCase {
    override class func setUp() {
        XCTFail("class setUp failed")
    }

    func testPasses() {}
}
```

Run `swift test`.

## Actual behavior (Linux)

```
Test Case 'ReproTests.testPasses' passed (0.0 seconds)
	 Executed 1 test, with 0 failures (0 unexpected) in 0.0 (0.0) seconds
```

Exit status 0.

## Expected behavior (as on macOS)

```
.../ReproTests.swift:5: error: ReproTests : failed - class setUp failed
	 Executed 1 test, with 1 failure (0 unexpected) in 0.001 (0.001) seconds
```

Exit status 1.

## Where it happens

`_XCTEvaluateAssertion` records a failure only when `XCTCurrentTestCase` is set, and no test case is current while the suite runs the class-level methods:
https://github.com/swiftlang/swift-corelibs-xctest/blob/4361bfb6eeb33dfbc5281df88d61edb40dfc945b/Sources/XCTest/Public/XCTAssert.swift#L97-L132

Apple's XCTest counts the failure on the class's suite. Doing the same here takes more than recording it on the current suite's run: `XCTestSuiteRun.failureCount` is the sum of its child runs, so it would also have to include the suite's own failures, and `PrintObserver` prints only a test case's. If that is too large a change, printing the dropped failure to the console would at least make it visible.

## Environment

- Swift 6.4.4 (`swift:6.4.4-noble`), Ubuntu 24.04, arm64
- Compared with Apple Swift 6.4.4 on macOS, arm64
- Not run on a development snapshot; `XCTAssert.swift` is identical on `main` at 4361bfb
