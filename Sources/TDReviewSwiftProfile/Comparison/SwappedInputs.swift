import TDReviewCore

/// E148 (#111): whether a test that reads stricter tries another value in place of one that it did. The added check
/// says nothing about that, so the edit isn't only stricter.
///
/// An input was swapped when a literal of the old test is nowhere in the new one, and the new one has a literal that
/// the old one hadn't, in a like place (``LiteralPlace``). One that only went, with a retry loop, a fallback or a
/// condition, was mostly no input of the code under test.
struct SwappedInputs {
    private struct Input {
        var text: String
        var place: LiteralPlace
        var range: LiteralRange?
    }

    let found: Bool

    init(base: InventoryEntry, head: InventoryEntry, pairing: LocalBindingPairing) {
        let (old, new) = (base.comparedBody, head.comparedBody)
        let before = Self.inputs(old, side: .base, pairing: pairing)
        let after = Self.inputs(new, side: .head, pairing: pairing)
        let arguments = (old: base.arguments?.text ?? "", new: head.arguments?.text ?? "")
        let newCases = Set(Self.ranges(in: arguments.new)).subtracting(Self.ranges(in: arguments.old))
            .map { LiteralRange(bounds: $0, isTried: true) }
        let ranges = after.compactMap(\.range) + newCases
        let oldRanges = before.compactMap(\.range)

        func isStillTried(_ input: Input) -> Bool {
            if after.contains(where: { Self.isSame($0.text, input.text) }) { return true }
            if let own = input.range {
                // `0..<3` and `0...2` are one range.
                if ranges.contains(where: { $0.contains(own.bounds) && ($0.isTried || !own.isTried) }) { return true }
            } else if let value = Int(input.text.filter { $0 != " " }) {
                if ranges.contains(where: { $0.isTried && $0.contains(value...value) && !oldRanges.contains($0) }) {
                    return true
                }
            }
            return Self.count(input.text, in: arguments.new) > Self.count(input.text, in: arguments.old)
        }
        let gone = before.filter { !isStillTried($0) }
        let gained = after.filter { input in !before.contains { Self.isSame($0.text, input.text) } }
        let isSwapped = gone.contains { old in
            gained.contains { $0.place == old.place || (old.place == .code && $0.place == .loop) }
        }
        let hasFewerTrials = zip(old.trialBudgets, new.trialBudgets).contains { old, new in
            old.flatMap { old in new.map { $0 < old } } ?? false
        }
        found = pairing.swapsLiteralReads || hasFewerTrials || isSwapped
    }

    /// `lower...upper` or `lower..<upper`; `nil` for an empty range and for another operator.
    static func range(_ lower: Int, _ sign: String, _ upper: Int) -> ClosedRange<Int>? {
        switch sign {
        case "..." where lower <= upper:
            lower...upper

        case "..<" where lower < upper:
            lower...(upper - 1)

        default:
            nil
        }
    }

    private static func inputs(
        _ body: BodyFacts, side: LocalBindingPairing.Side, pairing: LocalBindingPairing
    ) -> [Input] {
        pairing.indexedInputs(body.inputLiterals, side: side).compactMap { index, text in
            let place = body.literalPlaces[index] ?? .code
            return place == .unused ? nil : Input(text: text, place: place, range: body.literalRanges[index])
        }
    }

    /// `.small` and `Size.small` are one value.
    private static func isSame(_ one: String, _ other: String) -> Bool {
        one == other || (one.hasPrefix(".") && other.hasSuffix(one)) || (other.hasPrefix(".") && one.hasSuffix(other))
    }

    /// How often the tokens of `arguments` have the value `text`; the 5 of `-5` is another one.
    private static func count(_ text: String, in arguments: String) -> Int {
        let tokens = arguments.split(separator: " ")
        // `Size . small` is there as `. small` too.
        let isMember = text.first?.isLetter == true || text.hasPrefix(".")
        let member = isMember ? text.lastIndex(of: ".").map { text[$0...] } : nil
        let value = (member ?? text[...]).split(separator: " ")
        guard !value.isEmpty, tokens.count >= value.count else { return 0 }
        return (0...(tokens.count - value.count)).count { start in
            tokens[start..<(start + value.count)].elementsEqual(value) && (start == 0 || tokens[start - 1] != "-")
        }
    }

    private static func ranges(in arguments: String) -> [ClosedRange<Int>] {
        let tokens = arguments.split(separator: " ").map(String.init)
        return tokens.indices.compactMap { middle in
            guard tokens[middle] == "..." || tokens[middle] == "..<", middle > 0,
                  let lower = Int(tokens[middle - 1]) else {
                return nil
            }
            let isNegative = middle > 1 && tokens[middle - 2] == "-"
            let rest = tokens[(middle + 1)...]
            guard let upper = Int(rest.prefix(rest.first == "-" ? 2 : 1).joined()) else { return nil }
            return range(isNegative ? -lower : lower, tokens[middle], upper)
        }
    }
}
