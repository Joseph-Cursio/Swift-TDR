import TDReviewCore

/// One revision's Swift files as classification inventories them (D6, D19).
struct RevisionFiles {
    /// The files read, and each one's test target (`nil`: in none, not inventoried).
    var built: [SourceFile]
    var testModule: (String) -> String?
    /// D6: files a test target leaves out, and the target each belongs to by its place, or came from.
    var unbuilt: [SourceFile]
    var unbuiltModule: (String) -> String?
    /// The target each unbuilt file that is in none now came from (``FilesOutsideTargets``).
    var formerModules: [String: String]

    /// The files `layout` places (D19).
    init(
        built: [SourceFile], unbuilt: [SourceFile], layout: SwiftPackageLayout, formerModules: [String: String] = [:]
    ) {
        self.built = built
        testModule = layout.testModule(forSwiftFile:)
        self.unbuilt = unbuilt
        self.formerModules = formerModules
        unbuiltModule = { layout.unbuiltTestModule(forSwiftFile: $0) ?? formerModules[$0] }
    }
}
