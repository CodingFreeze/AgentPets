import Foundation

/// Decides which ended pets have lingered long enough to be removed. Pure.
/// `lingerSeconds <= 0` disables auto-removal entirely (manual-only).
public enum DoneLingerEvaluator {
    public static func expiredIds(
        sessions: [PetSession],
        now: Date,
        lingerSeconds: Double
    ) -> [String] {
        guard lingerSeconds > 0 else { return [] }
        return sessions
            .filter { $0.endedAt != nil }
            .filter { now.timeIntervalSince($0.endedAt!) >= lingerSeconds }
            .map(\.id)
    }
}
