import AppKit
import SwiftUI

@main
struct AgentPetsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Agent Pets", systemImage: "pawprint") {
            Button("Demo") {
                appDelegate.runDemo()
            }
            Button("Line Up") {
                appDelegate.lineUpPets()
            }
            Divider()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}
