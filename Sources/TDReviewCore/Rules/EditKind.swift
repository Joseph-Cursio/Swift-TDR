/// How a Modified row's test was edited (CL-3, §6.4, E42): what M1, M2 and M2s tell apart.
public enum EditKind: Hashable, Sendable {
    case structural
    case input
    case assertive(AssertionDirection)

    /// The edit kind of a Modified row's class and direction; `nil` for other classes.
    /// A missing or `equivalent` direction reads `unknown`; expectation-rerecorded is assertive.
    /// An input edit that only adds cases is as much a tightening as an added assertion (E138).
    public static func of(_ changeClass: ChangeClass, direction: AssertionDirection?) -> Self? {
        switch changeClass {
        case .modifiedStructural:
            return .structural

        case .modifiedInput:
            return direction == .stricter ? .assertive(.stricter) : .input

        case .modifiedAssertive, .expectationRerecorded:
            let read = direction ?? .unknown
            return .assertive(read == .equivalent ? .unknown : read)

        default:
            return nil
        }
    }
}
