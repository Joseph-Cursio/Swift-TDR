/// Flags a row can carry beside its class.
public enum RowFlag: String, CaseIterable, Hashable, Sendable, Codable {
    /// The key collided once location was removed; the file path is the tie-breaker (ID-3).
    case locationDependent = "location-dependent"
    /// Under conditional compilation or platform guards (CL-6).
    case configDependent = "config-dependent"
    /// A "structural" edit whose versions disagreed on the same code (CL-8).
    case classifierContradiction = "classifier-contradiction"
    /// The test body reaches a property check that draws inputs at random (§11.2).
    case randomisedInputs = "randomised-inputs"
    /// CL-2, SW-14: under `--support-scope callgraph`, the call graph left out support causes
    /// the target-wide default would have given this row.
    case narrowed
    /// E106 (CL-3): the test's body includes at least one assertion helper of its own suite, so a
    /// change to that helper reads as a change to the test, not as Support-affected.
    case foldedHelper = "folded-helper"
}
