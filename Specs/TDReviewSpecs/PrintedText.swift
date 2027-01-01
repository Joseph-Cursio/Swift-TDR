import Foundation
import Gherkin

/// Text that TD-Review prints, and what a Then step can say of it. A failure shows all of it.
struct PrintedText {
    /// What the text is, as a sentence starts with it.
    let what: String
    let text: String

    /// Fails unless `lines` are in the text, whole and one after another.
    func expectLines(_ lines: String) throws {
        try Gherkin.expect(!lines.isEmpty, "The step gives no line.")
        try check(("\n" + text + "\n").contains("\n" + lines + "\n"), "has no such lines")
    }

    func expectMention(of words: String) throws {
        try Gherkin.expect(!words.isEmpty, "The step gives no text.")
        try check(text.contains(words), "doesn't mention \"\(words)\"")
    }

    func expectNoMention(of words: String) throws {
        try Gherkin.expect(!words.isEmpty, "The step gives no text.")
        try check(!text.contains(words), "mentions \"\(words)\"")
    }

    func expectNothing() throws {
        try check(text.isEmpty, "isn't empty")
    }

    /// Fails unless both are in the text, `first` first.
    func expect(_ first: String, before second: String) throws {
        try expectMention(of: first)
        try expectMention(of: second)
        guard let start = text.range(of: first), let end = text.range(of: second) else { return }
        try check(start.lowerBound < end.lowerBound, "has \"\(second)\" before \"\(first)\"")
    }

    private func check(_ isTrue: Bool, _ failure: String) throws {
        try Gherkin.expect(isTrue, "\(what) \(failure). It is:\n\(text)")
    }
}
