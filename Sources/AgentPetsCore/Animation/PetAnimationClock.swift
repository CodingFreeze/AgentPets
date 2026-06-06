import Foundation

public enum PetAnimationClock {
    public static func frameIndex(at elapsed: TimeInterval, clip: PetAnimationClip) -> Int {
        let frames = max(clip.frames, 1)
        let fps = clip.fps > 0 ? clip.fps : 1
        let rawIndex = Int(floor(elapsed * fps))

        guard frames > 1 else {
            return 0
        }

        if clip.loop {
            return rawIndex % frames
        }

        return min(rawIndex, frames - 1)
    }
}
