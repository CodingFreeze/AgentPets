import AppKit
import AgentPetsCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = SessionStore()
    private var server: LocalStatusServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let server = LocalStatusServer(store: store)
        do {
            try server.start()
            self.server = server
        } catch {
            print("Failed to start AgentPets API: \(error)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        server?.stop()
    }

    func runDemo() {
        NotificationCenter.default.post(name: .agentPetsDemoRequested, object: nil)
    }

    func lineUpPets() {
        NotificationCenter.default.post(
            name: .agentPetsLineupRequested,
            object: LineupRequest(edge: .right, spacing: 12)
        )
    }
}
