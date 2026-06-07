import SwiftUI
import AgentPetsCore

struct DashboardView: View {
    @ObservedObject var model: DashboardModel

    var body: some View {
        NavigationSplitView {
            PetSidebarView(model: model).navigationSplitViewColumnWidth(236)
        } detail: {
            switch model.selection {
            case .pet(let id):
                if let pet = model.pet(id) {
                    PetDetailView(model: model, pet: pet).id(id)
                } else {
                    Text("Pet ended").foregroundStyle(.secondary)
                }
            case .defaults:
                DefaultsView(model: model)
            }
        }
        .tint(DT.accent)
        .frame(minWidth: 720, minHeight: 480)
    }
}
