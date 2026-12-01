import ProbeLib
import Testing

@Suite("Crash probes")
struct CrashProbes {
    @Test("CRASH: fatalError (process dies, SW-19)") func traps() {
        ProbeLib.trap()
    }

    @Test("PASS beside the crash") func bystander() {
        #expect(ProbeLib.double(1) == 2)
    }
}
