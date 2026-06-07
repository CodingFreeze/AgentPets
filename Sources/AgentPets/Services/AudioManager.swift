import Foundation
import AppKit
import AgentPetsCore

@MainActor
final class AudioManager {
    var isMuted = false
    var minimumInterval: TimeInterval = 30

    private let manifest: SoundManifest
    private var soundsByEvent: [PetSoundEvent: NSSound] = [:]
    private var lastPlayedAtByEvent: [PetSoundEvent: Date] = [:]
    private let dateProvider: () -> Date

    init(dateProvider: @escaping () -> Date = Date.init) {
        self.manifest = SoundManifest.load() ?? SoundManifest(volume: 0.16, events: [:])
        self.dateProvider = dateProvider
    }

    /// Play the transition sound for a state change.
    ///
    /// - Parameters:
    ///   - oldState: The previous pet state (nil on first spawn).
    ///   - newState: The state being transitioned into.
    ///   - soundEnabled: Per-pet sound override that controls whether this
    ///     pet participates in sound at the config level.
    ///     * `nil`   – inherit global behaviour; the `isMuted` gate in
    ///                 `play()` decides whether sound is emitted.
    ///     * `false` – suppress sound for this pet unconditionally.
    ///     * `true`  – this pet's sound is explicitly on (overrides a
    ///                 config-level "sound off" default), but the user's
    ///                 runtime master-mute (`isMuted`) is still respected.
    ///                 If the user has muted the app, no sound plays even
    ///                 when this value is `true`.
    func playTransition(from oldState: AgentPetState?, to newState: AgentPetState, soundEnabled: Bool? = nil) {
        guard oldState != newState, let event = newState.soundEvent else {
            return
        }
        // If the caller passes an explicit per-pet override, honour it;
        // otherwise fall through to the existing isMuted gate inside play().
        // NOTE: per-pet `true` does NOT bypass the master mute — isMuted is
        // a deliberate user-toggled switch, not a config-derived default.
        if let soundEnabled {
            guard soundEnabled else { return }
        }
        play(event)
    }

    private func play(_ event: PetSoundEvent) {
        guard !isMuted else { return }

        let now = dateProvider()
        if let last = lastPlayedAtByEvent[event],
           now.timeIntervalSince(last) < minimumInterval {
            return
        }
        lastPlayedAtByEvent[event] = now

        guard let sound = sound(for: event) else { return }
        sound.volume = Float(manifest.volume)
        sound.play()
    }

    private func sound(for event: PetSoundEvent) -> NSSound? {
        if let sound = soundsByEvent[event] {
            return sound
        }

        guard let file = manifest.events[event.rawValue],
              let url = Bundle.module.resourceURL(
                named: file.deletingPathExtension,
                extension: file.pathExtension,
                subdirectories: ["Sounds"]
              ),
              let sound = NSSound(contentsOf: url, byReference: false) else {
            return nil
        }

        soundsByEvent[event] = sound
        return sound
    }
}

private struct SoundManifest: Decodable {
    var volume: Double
    var events: [String: String]

    static func load() -> SoundManifest? {
        guard let url = Bundle.module.resourceURL(
            named: "sounds",
            extension: "json",
            subdirectories: ["Sounds"]
        ), let data = try? Data(contentsOf: url) else {
            return nil
        }

        return try? JSONDecoder().decode(SoundManifest.self, from: data)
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
