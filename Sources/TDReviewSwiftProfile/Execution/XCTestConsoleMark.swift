import Foundation

/// The first or last line of a test on macOS's console, `Test Case '-[Module.Class method]' started.` or
/// `… failed (0.1 seconds).`, wherever it stands on its line (SW-3, E113).
struct XCTestConsoleMark: Hashable {
    enum Kind { case started, finished }

    var kind: Kind
    var id: String
    /// What stands before it on its line.
    var prefix: Substring

    /// `nil` when `text` does not end with such a line. XCTest ends its lines, so nothing follows one.
    init?(_ text: Substring) {
        let isStart = text.hasSuffix("]' started.")
        guard isStart || text.hasSuffix(" seconds)."),
              let open = text.range(of: "Test Case '-[", options: .backwards) else {
            return nil
        }
        switch XCTestConsoleLine.parse(text[open.lowerBound...]) {
        case .started(let id):
            kind = .started
            self.id = id

        case .finished(let id):
            kind = .finished
            self.id = id

        default:
            return nil
        }
        prefix = text[..<open.lowerBound]
    }
}
