import SwiftUI
import AgentPetsCore

/// Shared visual tokens for the dashboard view layer.
enum DT {
    /// Warm coral accent used as the window tint.
    static let accent = Color(red: 0.86, green: 0.42, blue: 0.30)

    /// Monospaced caption font for status metadata.
    static let mono = Font.system(.caption, design: .monospaced)

    /// Status dot / label color for a given pet state.
    static func stateColor(_ s: AgentPetState) -> Color {
        switch s {
        case .coding, .researching:
            return .green
        case .done:
            return .blue
        case .waitingForUser, .blocked:
            return .orange
        case .error:
            return .red
        case .idle, .longRunning:
            return .secondary
        }
    }

    /// Emoji glyph for a given appearance identifier.
    static func emoji(_ appearanceId: String) -> String {
        PetRoster.shared.icon(for: appearanceId)
    }
}

struct DashboardSection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)
            Divider()
            content
        }
    }
}

/// Category-grouped appearance picker, driven by PetRoster.
struct AppearancePicker: View {
    let selection: String
    let onChange: (String) -> Void
    var body: some View {
        Picker("", selection: Binding(get: { selection }, set: onChange)) {
            ForEach(PetRoster.shared.grouped(), id: \.category.rawValue) { group in
                Section(group.category.displayName) {
                    ForEach(group.entries) { e in
                        Text("\(e.icon)  \(e.displayName)").tag(e.id)
                    }
                }
            }
        }
        .pickerStyle(.menu).labelsHidden().frame(width: 190)
    }
}
