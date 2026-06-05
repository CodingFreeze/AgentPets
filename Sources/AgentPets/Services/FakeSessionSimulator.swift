import Foundation
import AgentPetsCore

@MainActor
final class FakeSessionSimulator {
    private let store: SessionStore
    private var timer: Timer?
    private let demoIds = ["frontend", "research", "review", "deploy"]
    private let cycle: [AgentPetState] = [
        .coding,
        .researching,
        .longRunning,
        .waitingForUser,
        .done,
        .blocked,
        .error,
        .idle
    ]

    init(store: SessionStore) {
        self.store = store
    }

    func startDemo() {
        _ = store.spawn(id: "frontend", name: "Frontend", projectPath: nil, initialState: .coding)
        _ = store.spawn(id: "research", name: "Research", projectPath: nil, initialState: .researching)
        _ = store.spawn(id: "review", name: "Review", projectPath: nil, initialState: .waitingForUser)
        _ = store.spawn(id: "deploy", name: "Deploy", projectPath: nil, initialState: .done)
        NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.advance() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func advance() {
        for id in demoIds {
            guard let session = store.session(id: id),
                  let currentIndex = cycle.firstIndex(of: session.state) else {
                continue
            }
            let next = cycle[(currentIndex + 1) % cycle.count]
            _ = store.updateState(id: id, state: next, message: "Demo state: \(next.rawValue)")
        }
        NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)
    }
}
