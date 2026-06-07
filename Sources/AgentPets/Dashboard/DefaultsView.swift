import SwiftUI
import AgentPetsCore

struct DefaultsView: View {
    @ObservedObject var model: DashboardModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                section("Spawn defaults") {
                    LabeledContent("Default appearance") {
                        Picker("", selection: bind(\.defaultAppearance, default: "agent-cat")) {
                            Text("🐱 Cat").tag("agent-cat")
                            Text("🐶 Dog").tag("agent-dog")
                        }.pickerStyle(.segmented).frame(width: 190).labelsHidden()
                    }
                    LabeledContent("State depth") {
                        Picker("", selection: bind(\.defaultStateDepth, default: .rich)) {
                            Text("Rich").tag(StateDepth.rich)
                            Text("Coarse").tag(StateDepth.coarse)
                        }.pickerStyle(.segmented).frame(width: 190).labelsHidden()
                    }
                    LabeledContent("Sound") {
                        Toggle("", isOn: bind(\.sound, default: true)).labelsHidden()
                    }
                    LabeledContent("Rotate appearances") {
                        Toggle("", isOn: bind(\.rotateAppearances, default: false)).labelsHidden()
                    }
                }

                section("Timing") {
                    LabeledContent("Long-running threshold (s)") {
                        Stepper(value: intBind(\.longRunningThresholdSeconds, default: 45),
                                in: 5...600, step: 5) {
                            Text("\(intValue(\.longRunningThresholdSeconds, default: 45))")
                                .font(DT.mono)
                        }.frame(width: 190)
                    }
                    LabeledContent("Done linger (s)") {
                        Stepper(value: intBind(\.doneLingerSeconds, default: 60),
                                in: 0...120, step: 1) {
                            Text("\(intValue(\.doneLingerSeconds, default: 60))")
                                .font(DT.mono)
                        }.frame(width: 190)
                    }
                }

                section("Per-tool defaults") {
                    toolAppearanceRow("Claude Code", tool: "claude-code", fallback: "agent-cat")
                    toolAppearanceRow("Codex", tool: "codex", fallback: "agent-dog")
                }

                Text("Per-pet settings override tool defaults, which override global defaults. "
                    + "Appearance, depth and sound apply to future spawns; timing applies live.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
        }
        .tint(DT.accent)
    }

    // MARK: - Per-tool appearance

    @ViewBuilder
    private func toolAppearanceRow(_ label: String, tool: String, fallback: String) -> some View {
        LabeledContent(label) {
            Picker("", selection: Binding(
                get: { model.defaults.toolDefaults[tool]?.appearance ?? fallback },
                set: { newValue in
                    var entry = model.defaults.toolDefaults[tool, default: PetToolDefault()]
                    entry.appearance = newValue
                    model.defaults.toolDefaults[tool] = entry
                    model.saveDefaults()
                })) {
                Text("🐱 Cat").tag("agent-cat")
                Text("🐶 Dog").tag("agent-dog")
            }.pickerStyle(.segmented).frame(width: 190).labelsHidden()
        }
    }

    // MARK: - Binding helpers (mutate model.defaults, then persist)

    private func bind<T>(_ keyPath: WritableKeyPath<AgentPetsConfig, T?>, default fallback: T) -> Binding<T> {
        Binding(
            get: { model.defaults[keyPath: keyPath] ?? fallback },
            set: { model.defaults[keyPath: keyPath] = $0; model.saveDefaults() })
    }

    private func intBind(_ keyPath: WritableKeyPath<AgentPetsConfig, Double?>, default fallback: Int) -> Binding<Int> {
        Binding(
            get: { intValue(keyPath, default: fallback) },
            set: { model.defaults[keyPath: keyPath] = Double($0); model.saveDefaults() })
    }

    private func intValue(_ keyPath: WritableKeyPath<AgentPetsConfig, Double?>, default fallback: Int) -> Int {
        model.defaults[keyPath: keyPath].map { Int($0) } ?? fallback
    }

    // MARK: - Section helper (local copy of the PetDetailView pattern)

    @ViewBuilder
    private func section(_ t: String, @ViewBuilder _ c: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t.uppercased()).font(.caption).fontWeight(.semibold)
                .foregroundStyle(.secondary).padding(.bottom, 2)
            Divider()
            c()
        }
    }
}
