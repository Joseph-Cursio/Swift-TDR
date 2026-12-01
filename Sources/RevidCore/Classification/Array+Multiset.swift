extension Array where Element: Hashable {
    /// The elements left after removing one occurrence per element of `other`: the
    /// multiset difference `self − other`, in `self`'s order.
    ///
    /// Silence markers (D4), support items (D9) and static case values (D8) are all
    /// compared as multisets, so a duplicate counts.
    func removingOccurrences(of other: [Element]) -> [Element] {
        var remaining: [Element: Int] = [:]
        for element in other {
            remaining[element, default: 0] += 1
        }
        var result: [Element] = []
        for element in self {
            if let count = remaining[element], count > 0 {
                remaining[element] = count - 1
            } else {
                result.append(element)
            }
        }
        return result
    }
}
