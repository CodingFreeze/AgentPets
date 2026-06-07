import SwiftUI
import AgentPetsCore

struct PetSidebarView: View {
    @ObservedObject var model: DashboardModel

    var body: some View {
        List(selection: Binding(
            get: { model.selection },
            set: { if let s = $0 { model.selection = s } })) {
            Section("Running") {
                if model.pets.isEmpty {
                    Text("No pets running")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.pets) { p in
                        HStack(spacing: 10) {
                            Text(DT.emoji(p.appearanceId)).font(.title3)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name)
                                    .fontWeight(.semibold)
                                    .lineLimit(1)
                                Text("\(p.state.rawValue) · \(p.tool)")
                                    .font(DT.mono)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Circle()
                                .fill(DT.stateColor(p.state))
                                .frame(width: 7, height: 7)
                        }
                        .tag(DashboardModel.Selection.pet(p.id))
                    }
                }
            }
            Section {
                Label("Defaults & rules", systemImage: "gearshape")
                    .tag(DashboardModel.Selection.defaults)
                Button { model.spawn() } label: {
                    Label("Spawn a pet…", systemImage: "plus")
                }
            }
        }
        .listStyle(.sidebar)
    }
}
