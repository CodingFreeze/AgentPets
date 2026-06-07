import AppKit
import AgentPetsCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let defaultLongRunningThresholdSeconds: Double = 45
    private static let defaultDoneLingerSeconds: Double = 60

    let store = SessionStore(positionStore: JSONPetPositionStore.applicationSupportStore())
    let audioManager = AudioManager()
    private var server: LocalStatusServer?
    private var panelManager: PetPanelManager?
    private var simulator: FakeSessionSimulator?
    private var longRunningMonitor: LongRunningMonitor?
    private var doneLingerMonitor: DoneLingerMonitor?
    private var observers: [NSObjectProtocol] = []
    private var menuBarController: MenuBarController?
    private var dashboardWindowController: DashboardWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        ProcessInfo.processInfo.disableAutomaticTermination("AgentPets keeps local API and overlay panels alive")

        let panelManager = PetPanelManager(store: store)
        self.panelManager = panelManager
        self.simulator = FakeSessionSimulator(store: store)

        let config = PetConfigLoader.applicationSupportLoader().loadGlobal()
        audioManager.configSoundEnabled = config?.sound ?? true
        let longRunningThreshold = config?.longRunningThresholdSeconds ?? Self.defaultLongRunningThresholdSeconds
        let doneLinger = config?.doneLingerSeconds ?? Self.defaultDoneLingerSeconds

        let longRunningMonitor = LongRunningMonitor(store: store, thresholdSeconds: longRunningThreshold)
        longRunningMonitor.start()
        self.longRunningMonitor = longRunningMonitor

        let doneLingerMonitor = DoneLingerMonitor(store: store, lingerSeconds: doneLinger)
        doneLingerMonitor.start()
        self.doneLingerMonitor = doneLingerMonitor

        let server = LocalStatusServer(store: store, audioManager: audioManager)
        do {
            try server.start()
            self.server = server
        } catch {
            print("Failed to start AgentPets API: \(error)")
        }

        let dashboardModel = DashboardModel(store: store)
        let windowController = DashboardWindowController(model: dashboardModel)
        self.dashboardWindowController = windowController
        self.menuBarController = MenuBarController { [weak windowController] in windowController?.toggle() }

        observers.append(NotificationCenter.default.addObserver(
            forName: .agentPetsConfigChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let updated = PetConfigLoader.applicationSupportLoader().loadGlobal()
                self.audioManager.configSoundEnabled = updated?.sound ?? true
                self.longRunningMonitor?.thresholdSeconds = updated?.longRunningThresholdSeconds ?? Self.defaultLongRunningThresholdSeconds
                self.doneLingerMonitor?.lingerSeconds = updated?.doneLingerSeconds ?? Self.defaultDoneLingerSeconds
            }
        })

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
        doneLingerMonitor?.stop()
    }

    func runDemo() {
        NotificationCenter.default.post(name: .agentPetsDemoRequested, object: nil)
    }

    func lineUpPets() {
        panelManager?.lineUp(edge: .right, spacing: 12)
    }
}
