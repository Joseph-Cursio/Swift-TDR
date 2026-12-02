/// Parity arithmetic.
public enum Parity {
    /// `n` with its lowest bit flipped.
    public static func flip(_ n: Int) -> Int {
        n == 1 ? 1 : n ^ 1
    }
}
