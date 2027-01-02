import Foundation
import Synchronization
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// NFR-7, E13: what an interrupted run must remove: the sessions of running commands, scratch
/// directories and whatever registered actions remove. On SIGINT, SIGTERM or SIGHUP (E132) nothing
/// new is spawned, every process of every registered session is killed, the directories are
/// removed and the actions run before TD-Review exits.
public final class CleanupRegistry: Sendable {
    public static let shared = CleanupRegistry()

    private struct State {
        var sessions: Set<pid_t> = []
        var directories: Set<String> = []
        /// Those of `directories` that stay after an interrupt.
        var kept: Set<String> = []
        var sources: [any DispatchSourceSignal] = []
        var actions: [@Sendable () -> Void] = []
        var cancelled = false
    }

    /// What an interrupt has to end and remove.
    struct Remains {
        var sessions: Set<pid_t>
        var directories: Set<String>
        var actions: [@Sendable () -> Void]
    }

    private let state = Mutex(State())

    /// Runs `body`, which spawns a session leader, and registers its session, under the lock
    /// an interrupt takes: a command is either never started or killed by the interrupt. Once
    /// interrupted, the caller is parked until the handler exits, so the run cannot read the
    /// refusal as a result and finish first.
    func spawn(_ body: () throws -> pid_t) throws -> pid_t {
        let pid = try state.withLock { state -> pid_t? in
            guard !state.cancelled else {
                return nil
            }
            let pid = try body()
            state.sessions.insert(pid)
            // For `td-review clean`, should this TD-Review be killed and clean up nothing itself (E135).
            state.directories.forEach { ScratchRuns.record(session: pid, in: $0) }
            return pid
        }
        guard let pid else {
            Self.park()
        }
        return pid
    }

    /// Parks the calling thread if an interrupt is under way, so TD-Review exits with the
    /// interrupt's status rather than finishing the run (call before printing a report).
    public func waitIfInterrupted() {
        if state.withLock({ $0.cancelled }) {
            Self.park()
        }
    }

    /// The run is over, and what it registered is done: a signal now ends TD-Review at once, as it does any program
    /// that only prints (E156). Waits if an interrupt was first.
    public func finish() {
        let isInterrupted = state.withLock { state in
            guard !state.cancelled else {
                return true
            }
            state.actions = []
            for source in state.sources {
                source.cancel()
            }
            if !state.sources.isEmpty {
                Self.handledSignals.forEach { signal($0, SIG_DFL) }
            }
            state.sources = []
            return false
        }
        if isInterrupted {
            Self.park()
        }
    }

    private static func park() -> Never {
        while true {
            Thread.sleep(forTimeInterval: 60)
        }
    }

    func unregister(session: pid_t) {
        state.withLock { _ = $0.sessions.remove(session) }
    }

    /// `directory` is removed on an interrupt, unless it `isKept` (`--keep-workspaces`, E135). Register it before
    /// creating it: once interrupted, the caller is parked, as what it created then would stay (E156).
    public func register(directory: String, isKept: Bool = false) {
        let isInterrupted = state.withLock { state in
            guard !state.cancelled else {
                return true
            }
            state.directories.insert(directory)
            if isKept {
                state.kept.insert(directory)
            }
            return false
        }
        if isInterrupted {
            Self.park()
        }
    }

    public func unregister(directory: String) {
        state.withLock { state in
            state.directories.remove(directory)
            state.kept.remove(directory)
        }
    }

    /// Adds work an interrupt does after removing the directories (SwiftPM's lock files, say).
    public func register(onInterrupt action: @escaping @Sendable () -> Void) {
        state.withLock { $0.actions.append(action) }
    }

    /// The signals TD-Review handles itself. Their handlers set them to `SIG_IGN`, which a spawned
    /// command would inherit; `SupervisedProcess` resets them to the default in every child (E103).
    ///
    /// E132: SIGHUP, which a closed terminal sends, is one of them unless TD-Review was started with it
    /// ignored. That is how `nohup` asks a command to go on, and its children then inherit it as it was.
    /// Read once, before TD-Review changes any of them: both readers come here first.
    static let handledSignals = isIgnored(SIGHUP) ? [SIGINT, SIGTERM] : [SIGINT, SIGTERM, SIGHUP]

    private static func isIgnored(_ signalNumber: Int32) -> Bool {
        var current = sigaction()
        sigaction(signalNumber, nil, &current)
        #if canImport(Darwin)
        let handler = current.__sigaction_u.__sa_handler
        #else
        let handler = current.__sigaction_handler.sa_handler
        #endif
        return unsafeBitCast(handler, to: Int.self) == unsafeBitCast(SIG_IGN, to: Int.self)
    }

    /// Installs the handlers of ``handledSignals`` once.
    public func installSignalHandlers() {
        state.withLock { state in
            guard state.sources.isEmpty else { return }
            for signalNumber in Self.handledSignals {
                signal(signalNumber, SIG_IGN)
                let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .global())
                source.setEventHandler { [weak self] in
                    self?.interrupt(signal: signalNumber)
                }
                source.resume()
                state.sources.append(source)
            }
        }
    }

    /// Refuses new commands, kills every registered session, removes every registered
    /// directory and exits with 128 + the signal number. The directories are removed a second
    /// time after a pause, for files the main thread wrote while the first pass ran. A second
    /// signal, such as a window closed after Control-C, waits for the first one's exit.
    private func interrupt(signal signalNumber: Int32) -> Never {
        guard let remains = beginInterrupt() else {
            Self.park()
        }
        for leader in remains.sessions {
            ProcessSession(leader: leader).killMembers(sparingLeader: false)
        }
        for pass in 0..<2 {
            if pass > 0 {
                Thread.sleep(forTimeInterval: 0.5)
            }
            for directory in remains.directories {
                try? FileManager.default.removeItem(atPath: directory)
            }
        }
        remains.actions.forEach { $0() }
        exit(128 + signalNumber)
    }

    /// Refuses new commands from now on. The first interrupt gets what it has to clean up, any later one `nil`.
    func beginInterrupt() -> Remains? {
        state.withLock { state in
            guard !state.cancelled else {
                return nil
            }
            state.cancelled = true
            return Remains(
                sessions: state.sessions, directories: state.directories.subtracting(state.kept), actions: state.actions
            )
        }
    }
}
