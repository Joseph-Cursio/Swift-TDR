import RevidCore

/// What the pipeline carries from one arm to the next.
struct ArmContext {
    var scratch: String
    var analysis: SwiftRevisionAnalysis
    var streamVersion: String
    var toolchain: String
    var runners: [Arm: SwiftArmRunner] = [:]
    var disclosures: [String] = []
}
