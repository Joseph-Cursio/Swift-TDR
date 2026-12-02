import CrashLib
import Testing

/// `run.sh` runs `traps()` alone, as EX-9's isolated rerun does after a Swift Testing process
/// died (SW-19).
@Suite("Crash probes")
struct CrashProbes {
    @Test("CRASH: fatalError in production code") func traps() {
        #expect(Ledger.post(-1) == 0)
    }

    @Test("PASS: not run by run.sh") func bystander() {
        #expect(Ledger.post(1) == 2)
    }
}
