import SwiftUI
import AgentPetsCore

struct PetDetailView: View {
    @ObservedObject var model: DashboardModel
    let pet: PetSession
    @State private var name: String = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PetStageView(appearanceId: pet.appearanceId, state: pet.state, scale: pet.scale)
                    .frame(height: 188).frame(maxWidth: .infinity)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))

                section("Identity") {
                    LabeledContent("Name") {
                        TextField("Name", text: $name).frame(width: 190)
                            .focused($nameFocused)
                            .onSubmit { commitName() }
                    }
                    LabeledContent("Appearance") {
                        Picker("", selection: Binding(get: { pet.appearanceId },
                            set: { model.setAppearance(pet.id, $0) })) {
                            Text("🐱 Cat").tag("agent-cat")
                            Text("🐶 Dog").tag("agent-dog")
                        }.pickerStyle(.segmented).frame(width: 190).labelsHidden()
                    }
                    LabeledContent("Tool") {
                        Picker("", selection: Binding(get: { pet.tool },
                            set: { model.setTool(pet.id, $0) })) {
                            Text("Claude Code").tag("claude-code")
                            Text("Codex").tag("codex")
                        }.pickerStyle(.segmented).frame(width: 190).labelsHidden()
                    }
                }

                section("Status") {
                    LabeledContent("State") {
                        Picker("", selection: Binding(get: { pet.state },
                            set: { model.setState(pet.id, $0) })) {
                            ForEach(AgentPetState.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.frame(width: 190).labelsHidden()
                    }
                    HStack {
                        Button("Line up") {} // TODO: arrange overlay pets (later milestone)
                        Button("Remove", role: .destructive) { model.remove(pet.id) }
                    }
                }

                section("Appearance quality") {
                    LabeledContent("Size") {
                        Slider(value: Binding(get: { pet.scale }, set: { model.setScale(pet.id, $0) }),
                               in: SessionStore.scaleRange).frame(width: 190)
                    }
                    LabeledContent("Sound on this pet") {
                        Toggle("", isOn: Binding(get: { pet.soundEnabled ?? true },
                            set: { model.setSound(pet.id, $0) })).labelsHidden()
                    }
                }
            }
            .padding(24)
        }
        .onAppear { name = pet.name }
        .onChange(of: nameFocused) { _, focused in if !focused { commitName() } }
        .onDisappear { commitName() }
    }

    private func commitName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != pet.name else { return }
        model.rename(pet.id, trimmed)
    }

    @ViewBuilder
    func section(_ t: String, @ViewBuilder _ c: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t.uppercased()).font(.caption).fontWeight(.semibold)
                .foregroundStyle(.secondary).padding(.bottom, 2)
            Divider()
            c()
        }
    }
}
