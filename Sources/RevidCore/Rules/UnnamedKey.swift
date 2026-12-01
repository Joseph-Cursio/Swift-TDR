/// FI-5: an unnamed family's class and the arms holding an unnamed D or declared value.
struct UnnamedKey: Hashable, Sendable {
    var changeClass: ChangeClass
    var arms: [Arm]
}
