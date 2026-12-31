import SwiftUI

/// Clean-room HyperOS 2 Camera dark theme tokens tuned for Mali-G57 MC2 + AMOLED.
/// Derived from HyperOS Camera color hierarchy (pure black canvas, `#FFCE16` primary yellow,
/// `#FB2020` video red, `#C0FFFFFF` / `#7AFFFFFF` typography, `#3D000000` / `#1FFFFFFF` capsules).
/// Deliberately avoids stacked SwiftUI `Material` blurs to keep frame times crisp at 60 FPS.
public enum CamTheme {
    /// Pure black AMOLED canvas for top/bottom letterbox bands.
    public static let canvasBlack = Color(red: 0.0, green: 0.0, blue: 0.0)

    /// Signature HyperOS active yellow (`#FFCE16`) for active mode, zoom pill, Pro values, and focus reticle.
    public static let accentYellow = Color(red: 1.0, green: 0.808, blue: 0.086)

    /// Secondary warm amber (`#FFB908`) for selected tips and exposure sun indicator.
    public static let accentAmber = Color(red: 1.0, green: 0.725, blue: 0.031)

    /// Video shutter and live recording badge red (`#FB2020`).
    public static let recordRed = Color(red: 0.984, green: 0.125, blue: 0.125)

    /// Primary icon & label white (`#FFFFFF`).
    public static let textPrimary = Color.white

    /// Inactive mode carousel label white (`#C0FFFFFF`).
    public static let textSecondary = Color.white.opacity(0.75)

    /// Pro parameter labels, top menu labels, and minor ticks (`#7AFFFFFF`).
    public static let textMuted = Color.white.opacity(0.48)

    /// Zoom capsule background (`#3D000000` — 24% black).
    public static let zoomCapsuleBg = Color.black.opacity(0.24)

    /// Zoom capsule hairline stroke (`#1FFFFFFF` — 12% white).
    public static let zoomCapsuleStroke = Color.white.opacity(0.12)

    /// Translucent dark capsule fill (`#4D000000` — 30% black) for banners & badges.
    public static let capsuleDark = Color.black.opacity(0.30)

    /// Circular operation button background (`#1FFFFFFF`) for flip camera & menu chips.
    public static let operationPillBg = Color.white.opacity(0.12)

    /// Deeper dark surface (`#F0121214`) for Top Menu & More Modes panels (zero GPU blur cost).
    public static let topMenuSurface = Color(red: 0.071, green: 0.071, blue: 0.078).opacity(0.95)

    /// Deeper dark panel scrim (`#99000000`) for Pro dial tray.
    public static let panelScrim = Color.black.opacity(0.60)

    /// Subtle translucent pill highlight (`#26FFFFFF`).
    public static let pillHighlight = Color.white.opacity(0.15)

    /// Crisp 1 pt hairline border (`#26FFFFFF`).
    public static let hairline = Color.white.opacity(0.15)

    /// Standard fast HyperOS spring/ease UI transition curve.
    public static let quickAnimation: Animation = .easeOut(duration: 0.18)
}
