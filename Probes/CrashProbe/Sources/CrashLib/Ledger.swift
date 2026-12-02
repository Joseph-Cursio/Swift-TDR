/// Production code with two frames above the trap, so a backtrace shows whether production
/// frames are symbolicated (EX-9's "symbolicated production backtrace").
public enum Ledger {
    @inline(never)
    public static func post(_ amount: Int) -> Int {
        validated(amount) + 1
    }

    @inline(never)
    static func validated(_ amount: Int) -> Int {
        guard amount >= 0 else {
            fatalError("negative amount \(amount)")
        }
        return amount
    }
}
