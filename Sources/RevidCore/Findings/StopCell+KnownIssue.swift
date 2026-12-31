extension StopCell {
    /// E127: `arm`'s XFAIL cell, whose known issue wasn't seen on the old code.
    static func newKnownIssue(_ arm: Arm) -> Self {
        Self(
            arm: arm, text: "\(arm.rawValue) XFAIL (a known issue not seen on the old code)", isHarness: false,
            kind: "XFAIL"
        )
    }
}
