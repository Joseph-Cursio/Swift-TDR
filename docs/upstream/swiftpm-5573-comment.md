# Draft: comment on swiftlang/swift-package-manager issue 5573 (open)

Still reproducible with Swift 6.4.4 on Linux (`swift:6.4.4-noble`, arm64), with both the default Swift Build back end and `--build-system native`. I narrowed it down to two cases:

| Test class | Inherited tests run on Linux? |
|---|---|
| Subclass that also declares a test of its own | yes |
| Subclass that overrides the inherited test | yes |
| Subclass with no test method of its own (the case in this issue) | **no** |
| Subclass whose base class is in another module | **no**, only its own tests |

On macOS all of them run.

```swift
// swift-tools-version:6.0
import PackageDescription
let package = Package(name: "Repro", targets: [
    .target(name: "Support"),
    .testTarget(name: "ReproTests", dependencies: ["Support"]),
])
```

```swift
// Sources/Support/Support.swift
import XCTest

open class SupportBase: XCTestCase {
    public func testInSupport() {}
}
```

```swift
// Tests/ReproTests/ReproTests.swift
import Support
import XCTest

class Base: XCTestCase { func testInBase() {} }

final class Empty: Base {}
final class WithOwnTest: Base { func testOwn() {} }
final class Overriding: Base { override func testInBase() {} }
final class FromSupport: SupportBase { func testOwn() {} }
```

`swift test list` on Linux:

```
ReproTests.Base/testInBase
ReproTests.FromSupport/testOwn
ReproTests.Overriding/testInBase
ReproTests.WithOwnTest/testInBase
ReproTests.WithOwnTest/testOwn
```

macOS also lists `ReproTests.Empty/testInBase` and `ReproTests.FromSupport/testInSupport`. (It lists `Support.SupportBase/testInSupport` too, the base class's own test. That one is a separate matter: `Support` is not a test target.)

With the Swift Build back end, the two missing inherited tests follow from `IndexStore.listTests(in:)`:
https://github.com/swiftlang/swift-build/blob/74c0246661f0d78df2e291ca27743d8dcf9af695/Sources/SWBUtil/IndexStore.swift#L110-L137

- The result is built by iterating over the classes in `testMethods`. A class with no test method of its own is only in `inheritance`, so it is never visited. Iterating over the classes of both, and leaving out those with no methods after `flatten`, looks like it would fix the first case.
- `flatten` looks up the parent class in the same module only, so a base class from another module contributes nothing.

I have not tried a change, or run a development snapshot; that file is the same on `main` at 74c0246.
