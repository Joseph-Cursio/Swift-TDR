extension String {
    /// The text, or its first characters and `…` when it has more than `limit` Unicode scalars. Scalars, since one
    /// `Character` can hold any number of combining marks.
    func shortened(to limit: Int) -> String {
        guard unicodeScalars.count > limit else {
            return self
        }
        return String(unicodeScalars.prefix(limit - 1)) + "…"
    }
}
