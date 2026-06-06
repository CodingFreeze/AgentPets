import AppKit
import AgentPetsCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = SessionStore(positionStore: JSONPetPositionStore.applicationSupportStore())
    let audioManager = AudioManager()
    private var server: LocalStatusServer?
    private var panelManager: PetPanelManager?
    private var simulator: FakeSessionSimulator?
    private var longRunningMonitor: LongRunningMonitor?
    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        ProcessInfo.processInfo.disableAutomaticTermination("AgentPets keeps local API and overlay panels alive")

        let panelManager = PetPanelManager(store: store)
        self.panelManager = panelManager
        self.simulator = FakeSessionSimulator(store: store)

        let longRunningMonitor = LongRunningMonitor(store: store)
        longRunningMonitor.start()
        self.longRunningMonitor = longRunningMonitor

        let server = LocalStatusServer(store: store, audioManager: audioManager)
        do {
            try server.start()
            self.server = server
        } catch {
            print("Failed to start AgentPets API: \(error)")
        }

        observers.append(NotificationCenter.default.addObserver(
            forName: .agentPetsStoreChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.panelManager?.syncPanels() }
        })

        observers.append(NotificationCenter.default.addObserver(
            forName: .agentPetsLineupRequested,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let request = notification.object as? LineupRequest ?? LineupRequest()
            Task { @MainActor in
                self?.panelManager?.lineUp(edge: request.edge, spacing: request.spacing)
            }
        })

        observers.append(NotificationCenter.default.addObserver(
            forName: .agentPetsDemoRequested,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.simulator?.startDemo()
                self?.panelManager?.lineUp(edge: .right, spacing: 12)
            }
        })
    }

    func applicationWillTerminate(_ notification: Notification) {
        observers.forEach(NotificationCenter.default.removeObserver)
        simulator?.stop()
        server?.stop()
        longRunningMonitor?.stop()
    }

    func runDemo() {
        NotificationCenter.default.post(name: .agentPetsDemoRequested, object: nil)
    }

    func lineUpPets() {
        panelManager?.lineUp(edge: .right, spacing: 12)
    }
}
