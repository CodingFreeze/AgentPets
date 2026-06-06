import Foundation

public enum PetPanelMetrics {
    // The panel is a transparent window; only the sprite is visible. The panel is
    // deliberately much larger than the sprite so motion (bob/drift) and reaction
    // transforms (up to ~1.25x scale + ~12pt offset) never reach the window edge,
    // which would hard-clip the pet. Sprite ~72pt centered in a 128pt panel leaves
    // ~28pt of transform headroom on every side.
    public static let panelWidth: Double = 128
    public static let panelHeight: Double = 128

    public static let spriteWidth: Double = 72
    public static let spriteHeight: Double = 72

    public static let contentPadding: Double = 0

    public static let badgeDiameter: Double = 10
    public static let badgeOffsetX: Double = 4
    public static let badgeOffsetY: Double = -4

    public static var panelSize: PetSize {
        PetSize(width: panelWidth, height: panelHeight)
    }
}
