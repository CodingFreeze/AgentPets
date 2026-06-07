import SwiftUI
import AgentPetsCore

@MainActor
final class DashboardModel: ObservableObject {
    enum Selection: Hashable { case pet(String), defaults }
    @Published private(set) var pets: [PetSession] = []
    @Published var selection: Selection = .defaults
    @Published var defaults: AgentPetsConfig

    private let store: SessionStore
    private var observer: NSObjectProtocol?

    init(store: SessionStore) {
        self.store = store
        self.defaults = PetConfigLoader.applicationSupportLoader().loadGlobal() ?? AgentPetsConfig()
        refresh()
        observer = NotificationCenter.default.addObserver(
            forName: .agentPetsStoreChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        if let first = pets.first { selection = .pet(first.id) }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func refresh() { pets = store.sessions }
    func pet(_ id: String) -> PetSession? { store.session(id: id) }

    // Edit methods post .agentPetsStoreChanged so PetPanelManager (overlay) reacts immediately.
    // The observer above also fires on that notification — this is intentional: it keeps the model
    // consistent when external actors (API calls, monitors) mutate the store without going through here.
    private func changed() { NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil) }
    func rename(_ id: String, _ name: String) { store.rename(id: id, name: name); changed() }
    func setAppearance(_ id: String, _ a: String) { store.updateAppearance(id: id, appearanceId: a); changed() }
    func setTool(_ id: String, _ t: String) { store.updateTool(id: id, tool: t); changed() }
    func setState(_ id: String, _ s: AgentPetState) { store.updateState(id: id, state: s); changed() }
    func setScale(_ id: String, _ v: Double) { store.updateScale(id: id, scale: v); changed() }
    // setSound passes Bool? to match SessionStore.setSound(id:enabled:Bool?)
    func setSound(_ id: String, _ on: Bool) { store.setSound(id: id, enabled: on); changed() }
    func remove(_ id: String) { _ = store.remove(id: id); changed() }
    func lineUp() { NotificationCenter.default.post(name: .agentPetsLineupRequested, object: LineupRequest()) }
    func spawn() {
        let p = store.spawn(
            name: "Pet",
            initialState: .idle,
            appearanceId: defaults.defaultAppearance.map { PetAppearance.resolved(for: $0) } ?? PetAppearance.defaultId,
            soundEnabled: defaults.sound
        )
        changed()
        selection = .pet(p.id)
    }

    func saveDefaults() {
        do {
            try PetConfigWriter.writeGlobal(defaults)
            NotificationCenter.default.post(name: .agentPetsConfigChanged, object: nil)
        } catch {
            NSLog("AgentPets: failed to save config: \(error)")
        }
    }
}
