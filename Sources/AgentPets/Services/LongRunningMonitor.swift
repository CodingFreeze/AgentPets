import Foundation
import AgentPetsCore

/// Periodically promotes active pets that have gone quiet to `.longRunning`,
/// so a long task does not look frozen. Pure decision lives in `LongRunningEvaluator`.
@MainActor
final class LongRunningMonitor {
    private let store: SessionStore
    /// Intentionally settable (module-internal `var`) so AppDelegate can live-apply
    /// config changes from `.agentPetsConfigChanged` without restarting the monitor.
    var thresholdSeconds: Double
    private let interval: TimeInterval
    private var timer: Timer?

    init(store: SessionStore, thresholdSeconds: Double = 45, interval: TimeInterval = 10) {
        self.store = store
        self.thresholdSeconds = thresholdSeconds
        self.interval = interval
    }

    func start() {
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let ids = LongRunningEvaluator.staleActiveIds(
            sessions: store.sessions, now: Date(), thresholdSeconds: thresholdSeconds)
        guard !ids.isEmpty else { return }
        for id in ids {
            _ = store.updateState(id: id, state: .longRunning, message: store.session(id: id)?.lastMessage)
        }
        NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)
    }
}
