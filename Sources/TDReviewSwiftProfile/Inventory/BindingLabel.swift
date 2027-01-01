import SwiftSyntax

/// E106: a stretch of a composite body whose local bindings ``BodyFactsExtractor`` names
/// `label::name`, so D12's name pairing keeps one folded helper's locals apart from another's.
struct BindingLabel {
    var range: Range<AbsolutePosition>
    var label: String
}
