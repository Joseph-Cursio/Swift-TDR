# Draft: new issue for swiftlang/swift-build

**Title:** Generated XCTest entry point does not compile on Linux when an `XCTestCase` class is nested in another type

## Description

On Linux, one `XCTestCase` subclass declared inside another type breaks the test build of the whole package. The generated `test_entry_point.swift` refers to the class by its simple name, which is not in scope. The same package builds and runs on macOS.

This was reported for SwiftPM's native build system in swiftlang/swift-package-manager#7411, which was closed as a duplicate of swiftlang/swift-package-manager#5573. That issue is about inherited tests that are not discovered, which is a different failure: here the test is discovered, and the generated code does not compile. It still happens with the Swift Build back end, and with `--build-system native`.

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

enum Outer {
    final class NestedTests: XCTestCase {
        func testNested() {}
    }
}
```

Run `swift test` on Linux.

## Actual behavior

```
.../ReproTests-test-runner.build/DerivedSources/test_entry_point.swift:517:46: error: cannot find 'NestedTests' in scope
```

## Expected behavior

The package builds and `testNested` runs, as on macOS.

## Where it happens

`IndexStore.getTestsInfo` names a test method's class by the simple name of its `CHILDOF` symbol and does not follow that class's own parents:
https://github.com/swiftlang/swift-build/blob/74c0246661f0d78df2e291ca27743d8dcf9af695/Sources/SWBUtil/IndexStore.swift#L252-L265

`discoveredTestsFragment` then emits that name as the type (`NestedTests.testNested`):
https://github.com/swiftlang/swift-build/blob/74c0246661f0d78df2e291ca27743d8dcf9af695/Sources/SWBUniversalPlatform/TestEntryPointGenerationTaskAction.swift#L163-L171

Two nested classes with the same simple name in one module are also merged into one entry: with `A.T.testA` and `B.T.testB`, the generated file has a single `T` with both tests.

If qualified names are not practical, leaving out such a class with a warning would keep the rest of the package's tests buildable.

## Environment

- Swift 6.4.4 (`swift:6.4.4-noble`), Ubuntu 24.04, arm64
- Not run on a development snapshot; the code above is the same on `main` at 74c0246
