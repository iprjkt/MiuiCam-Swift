import SwiftUI

/// Clean-room HyperOS/MIUI Camera dark theme tokens tuned for Mali-G57 MC2 + AMOLED.
/// Deliberately avoids stacked SwiftUI `Material` blurs to keep frame times crisp at 60 FPS.
public enum CamTheme {
    /// Pure black AMOLED canvas for top/bottom letterbox bands.
    public static let canvasBlack = Color(red: 0.0, green: 0.0, blue: 0.0)

    /// Signature active yellow (`#FFCE16`) used for active mode, zoom pill, Pro values, and focus reticle.
    public static let accentYellow = Color(red: 1.0, green: 0.808, blue: 0.086)

    /// Secondary warm amber (`#FFB700`) used for HDR/AI active indicators and exposure icon.
    public static let accentAmber = Color(red: 1.0, green: 0.718, blue: 0.0)

    /// Video shutter and live recording badge red (`#E11B1B`).
    public static let recordRed = Color(red: 0.882, green: 0.106, blue: 0.106)

    /// Primary icon & label white (`#FFFFFF`).
    public static let textPrimary = Color.white

    /// Inactive carousel mode and subtle control white (`#C0FFFFFF`).
    public static let textSecondary = Color.white.opacity(0.75)

    /// Disabled control / minor ruler ticks (`#80FFFFFF`).
    public static let textMuted = Color.white.opacity(0.50)

    /// Translucent dark capsule fill (`#5C000000`) — zero GPU blur cost.
    public static let capsuleDark = Color.black.opacity(0.36)

    /// Deeper dark panel scrim (`#8C000000`) for Pro tray & expandable top drawer.
    public static let panelScrim = Color.black.opacity(0.55)

    /// Subtle translucent pill highlight (`#26FFFFFF`).
    public static let pillHighlight = Color.white.opacity(0.15)

    /// Crisp 1 pt hairline border (`#26FFFFFF`).
    public static let hairline = Color.white.opacity(0.16)

    /// Standard fast UI transition curve.
    public static let quickAnimation: Animation = .easeOut(duration: 0.18)
}
