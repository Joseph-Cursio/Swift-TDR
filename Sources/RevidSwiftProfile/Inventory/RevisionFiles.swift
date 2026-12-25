import RevidCore

/// One revision's Swift files as classification inventories them (D6, D19).
struct RevisionFiles {
    /// The files read, and each one's test target (`nil`: in none, not inventoried).
    var built: [SourceFile]
    var testModule: (String) -> String?
    /// D6: files a test target leaves out, and the target each belongs to by its place, or came from.
    var unbuilt: [SourceFile]
    var unbuiltModule: (String) -> String?

    /// `formerModules` give the target of an unbuilt file that is in none now (``FilesOutsideTargets``).
    init(
        built: [SourceFile], unbuilt: [SourceFile], layout: SwiftPackageLayout, formerModules: [String: String] = [:]
    ) {
        self.built = built
        testModule = layout.testModule(forSwiftFile:)
        self.unbuilt = unbuilt
        unbuiltModule = { layout.unbuiltTestModule(forSwiftFile: $0) ?? formerModules[$0] }
    }
}
