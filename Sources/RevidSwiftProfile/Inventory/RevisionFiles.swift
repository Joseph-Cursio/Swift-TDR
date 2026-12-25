import RevidCore

/// One revision's Swift files as classification inventories them (D6, D19).
struct RevisionFiles {
    /// The files read, and each one's test target (`nil`: in none, not inventoried).
    var built: [SourceFile]
    var testModule: (String) -> String?
    /// D6: files a test target leaves out, and the target each belongs to by its place.
    var unbuilt: [SourceFile]
    var unbuiltModule: (String) -> String?
}
