/// D21: a superclass a target names and doesn't declare.
struct OutsideSuperclass: Hashable {
    /// As written, without generic arguments: `Fixture`, `Support.Fixture`.
    var name: String
    /// The file that names it, whose imports say where it can come from.
    var file: String
}
