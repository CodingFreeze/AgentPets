import Foundation
import AgentPetsCore

/// Periodically removes pets that ended (SessionEnd) and have lingered as `.done`
/// past the configured window. `lingerSeconds <= 0` disables auto-removal (manual only).
/// Pure decision lives in `DoneLingerEvaluator`.
@MainActor
final class DoneLingerMonitor {
    private let store: SessionStore
    /// Intentionally settable (module-internal `var`) so AppDelegate can live-apply
    /// config changes from `.agentPetsConfigChanged` without restarting the monitor.
    var lingerSeconds: Double
    private let interval: TimeInterval
    private var timer: Timer?

    init(store: SessionStore, lingerSeconds: Double, interval: TimeInterval = 10) {
        self.store = store
        self.lingerSeconds = lingerSeconds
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
        let ids = DoneLingerEvaluator.expiredIds(
            sessions: store.sessions, now: Date(), lingerSeconds: lingerSeconds)
        guard !ids.isEmpty else { return }
        for id in ids {
            _ = store.remove(id: id)
        }
        NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)
    }
}
