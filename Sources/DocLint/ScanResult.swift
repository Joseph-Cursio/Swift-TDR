/// What `ReferenceScanner` read from one file.
struct ScanResult {
    /// Every reference, ranges and lists expanded, in the order found per kind.
    var references: [Reference] = []
    /// Ranges that name nothing.
    var malformed: [MalformedRange] = []
}
