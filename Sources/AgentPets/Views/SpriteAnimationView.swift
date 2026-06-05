import AppKit
import SwiftUI
import AgentPetsCore

struct SpriteAnimationView: View {
    let state: AgentPetState

    var body: some View {
        Group {
            if let image = SpriteCatalog.shared.image(for: state) {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                Text(shortLabel)
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
            }
        }
        .frame(width: 80, height: 80)
        .overlay(alignment: .bottomTrailing) {
            Text(shortLabel)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(3)
                .background(.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }

    private var shortLabel: String {
        switch state {
        case .idle: return "ID"
        case .coding: return "CD"
        case .researching: return "RS"
        case .waitingForUser: return "!!"
        case .done: return "OK"
        case .blocked: return "BL"
        case .error: return "ER"
        case .longRunning: return "LR"
        }
    }
}

private final class SpriteCatalog {
    static let shared = SpriteCatalog()

    private let manifest: SpriteManifest?
    private var imagesByFile: [String: NSImage] = [:]

    private init() {
        self.manifest = Self.loadManifest()
    }

    func image(for state: AgentPetState) -> NSImage? {
        guard let file = manifest?.animations[state.rawValue]?.file else {
            return nil
        }

        if let image = imagesByFile[file] {
            return image
        }

        guard let url = Bundle.module.resourceURL(
            named: file.deletingPathExtension,
            extension: file.pathExtension,
            subdirectory: "Pets/agent-cat"
        ), let image = NSImage(contentsOf: url) else {
            return nil
        }

        imagesByFile[file] = image
        return image
    }

    private static func loadManifest() -> SpriteManifest? {
        guard let url = Bundle.module.resourceURL(
            named: "manifest",
            extension: "json",
            subdirectory: "Pets/agent-cat"
        ), let data = try? Data(contentsOf: url) else {
            return nil
        }

        return try? JSONDecoder().decode(SpriteManifest.self, from: data)
    }
}

private struct SpriteManifest: Decodable {
    var animations: [String: SpriteAnimation]
}

private struct SpriteAnimation: Decodable {
    var file: String
}

private extension Bundle {
    func resourceURL(named name: String, extension pathExtension: String, subdirectory: String) -> URL? {
        url(forResource: name, withExtension: pathExtension, subdirectory: subdirectory) ??
            url(forResource: name, withExtension: pathExtension)
    }
}

private extension String {
    var pathExtension: String {
        (self as NSString).pathExtension
    }

    var deletingPathExtension: String {
        (self as NSString).deletingPathExtension
    }
}
