/// A file only the head has, so only the head's request lists it.
func rate(of cents: Int) -> Int {
    cents > 0 ? 20 : 0
}
