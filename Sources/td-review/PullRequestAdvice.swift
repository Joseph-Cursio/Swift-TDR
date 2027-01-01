/// `td-review pr 12` is the obvious thing to type for pull request 12 (#70). Neither `pr` nor `classify` takes such a
/// word, so the parser's error gets a sentence on what to do instead. Reading a hosted pull request is IN-4, not built.
enum PullRequestAdvice {
    /// `message`, the parser's error for `arguments` (the words after `td-review`), with the advice at the end of its
    /// first line if that line is about one word and the word means a pull request. An error about something else, such
    /// as a mistyped option with a number after it, stays as it is.
    static func added(to message: String, arguments: [String]) -> String {
        guard let command = arguments.first, ["pr", "classify"].contains(command) else {
            return message
        }
        for word in arguments.dropFirst() {
            let error = "Error: Unexpected argument '\(word)'"
            guard let number = pullRequest(word), message == error || message.hasPrefix(error + "\n") else {
                continue
            }
            return "\(error). To check a GitHub pull request, check it out first (gh pr checkout \(number)), then run "
                + "td-review \(command)" + message.dropFirst(error.count)
        }
        return message
    }

    /// The number in `12`, `#12` or `https://github.com/owner/name/pull/12`, without the scheme too, and with or
    /// without one of its pages at the end. A folder that has such a name isn't one.
    private static func pullRequest(_ word: String) -> Int? {
        let schemes = ["https://", "http://"]
        let address = schemes.first { word.hasPrefix($0) }.map { word.dropFirst($0.count) } ?? word[...]
        let parts = address.split(separator: "/", omittingEmptySubsequences: false)
        if parts.count >= 5, parts[3] == "pull", parts[0].contains("."), !parts[0].hasPrefix(".") {
            return positive(parts[4].prefix { $0 != "#" && $0 != "?" })
        }
        return positive(word.hasPrefix("#") ? word.dropFirst() : word[...])
    }

    private static func positive(_ digits: Substring) -> Int? {
        digits.allSatisfy { ("0"..."9").contains($0) } ? Int(digits).flatMap { $0 > 0 ? $0 : nil } : nil
    }
}
