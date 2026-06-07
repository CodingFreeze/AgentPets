import AppKit
import SwiftUI
import AgentPetsCore

struct AnimatedSpriteView: View {
    let state: AgentPetState
    let appearanceId: String
    let initialReaction: PetReaction
    let reactionScaleLimit: Double?

    @State private var reaction: PetReaction = .none
    @State private var reactionStart: TimeInterval = 0

    init(
        state: AgentPetState,
        appearanceId: String = PetAppearance.defaultId,
        initialReaction: PetReaction = .none,
        reactionScaleLimit: Double? = nil
    ) {
        self.state = state
        self.appearanceId = appearanceId
        self.initialReaction = initialReaction
        self.reactionScaleLimit = reactionScaleLimit
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let elapsed = context.date.timeIntervalSinceReferenceDate
            let reactionElapsed = reaction == .none ? nil : elapsed - reactionStart

            spriteContent(elapsed: elapsed)
                .petMotion(
                    state: state,
                    elapsed: elapsed,
                    reaction: reaction,
                    reactionElapsed: reactionElapsed,
                    reactionScaleLimit: reactionScaleLimit
                )
        }
        .onAppear {
            triggerReaction(initialReaction)
        }
        .onChange(of: initialReaction) { _, newValue in
            triggerReaction(newValue)
        }
        .onChange(of: state) { oldValue, newValue in
            triggerReaction(PetReaction.forTransition(from: oldValue, to: newValue))
        }
        .frame(
            width: PetPanelMetrics.spriteWidth,
            height: PetPanelMetrics.spriteHeight
        )
    }

    private func triggerReaction(_ nextReaction: PetReaction) {
        guard nextReaction != .none else {
            return
        }

        reaction = nextReaction
        reactionStart = Date.timeIntervalSinceReferenceDate
    }

    @ViewBuilder
    private func spriteContent(elapsed: TimeInterval) -> some View {
        let resolvedAppearanceId = PetAppearance.resolved(for: appearanceId)
        let catalog = PetSpriteCatalog.shared
        if let manifest = catalog.manifest(for: resolvedAppearanceId),
           let clip = PetAnimationResolver.clip(for: state, in: manifest),
           let image = catalog.image(for: clip.file, appearanceId: resolvedAppearanceId) {
            let frameIndex = PetAnimationClock.frameIndex(at: elapsed, clip: clip)
            let glowOpacity = PetMotionProfile.profile(for: state).glowOpacity

            ZStack {
                if glowOpacity > 0 {
                    Circle()
                        .fill(state.visualStyle.glowRole.color.opacity(glowOpacity * 0.35))
                        .frame(width: 56, height: 56)
                        .blur(radius: 8)
                }

                SpriteFrameView(image: image, clip: clip, frameIndex: frameIndex)
            }
        } else {
            Text(state.visualStyle.shortLabel)
                .font(.system(size: 24, weight: .bold, design: .monospaced))
        }
    }
}

private struct SpriteFrameView: View {
    let image: NSImage
    let clip: PetAnimationClip
    let frameIndex: Int

    var body: some View {
        // Scale the whole horizontal strip so each square cell is exactly `side`
        // points wide, then window onto the active cell from the LEADING edge.
        // A centered window (the previous bug) sampled the middle of the strip and
        // sliced across cell boundaries, clipping the sprite to a thin sliver.
        let side = CGFloat(PetPanelMetrics.spriteWidth)
        let frames = CGFloat(max(clip.frames, 1))

        Image(nsImage: image)
            .interpolation(.none)
            .resizable()
            .frame(width: side * frames, height: side, alignment: .leading)
            .offset(x: -side * CGFloat(frameIndex))
            .frame(width: side, height: side, alignment: .leading)
            .clipped()
    }
}

final class PetSpriteCatalog {
    static let shared = PetSpriteCatalog()

    private var manifestsByAppearance: [String: PetAnimationManifest] = [:]
    private var imagesByKey: [String: NSImage] = [:]

    private init() {}

    func manifest(for appearanceId: String) -> PetAnimationManifest? {
        if let manifest = manifestsByAppearance[appearanceId] {
            return manifest
        }

        guard let url = Bundle.module.resourceURL(
            named: "manifest",
            extension: "json",
            subdirectories: ["Pets/\(appearanceId)", appearanceId]
        ), let data = try? Data(contentsOf: url),
            let manifest = try? JSONDecoder().decode(PetAnimationManifest.self, from: data) else {
            return nil
        }

        manifestsByAppearance[appearanceId] = manifest
        return manifest
    }

    func image(for file: String, appearanceId: String) -> NSImage? {
        let cacheKey = "\(appearanceId)/\(file)"
        if let image = imagesByKey[cacheKey] {
            return image
        }

        guard let url = Bundle.module.resourceURL(
            named: file.deletingPathExtension,
            extension: file.pathExtension,
            subdirectories: ["Pets/\(appearanceId)", appearanceId]
        ), let image = NSImage(contentsOf: url) else {
            return nil
        }

        imagesByKey[cacheKey] = image
        return image
    }
}

private extension Bundle {
    func resourceURL(named name: String, extension pathExtension: String, subdirectories: [String]) -> URL? {
        for subdirectory in subdirectories {
            if let url = url(forResource: name, withExtension: pathExtension, subdirectory: subdirectory) {
                return url
            }
        }
        return url(forResource: name, withExtension: pathExtension)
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
