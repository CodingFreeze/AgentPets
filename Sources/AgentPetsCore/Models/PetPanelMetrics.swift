import Foundation

public enum PetPanelMetrics {
    public static let panelWidth: Double = 80
    public static let panelHeight: Double = 88

    public static let spriteWidth: Double = 80
    public static let spriteHeight: Double = 80

    public static let contentPadding: Double = 0

    public static let badgeDiameter: Double = 10
    public static let badgeOffsetX: Double = 4
    public static let badgeOffsetY: Double = -4

    public static var panelSize: PetSize {
        PetSize(width: panelWidth, height: panelHeight)
    }
}
