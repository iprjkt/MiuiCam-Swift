import SwiftUI

/// Reusable template-tinted vector icon view backed exclusively by extracted authentic
/// `MiuiCamera.apk` SVG/PDF assets in `Sources/Resources/Assets.xcassets/CameraIcons` (zero SF Symbols).
public struct CamVectorIcon: View {
    public let name: String
    public let size: CGFloat
    public let color: Color

    public init(_ name: String, size: CGFloat, color: Color = DesignTokens.Colors.textPrimary) {
        self.name = name
        self.size = size
        self.color = color
    }

    public var body: some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundColor(color)
    }
}

/// Frosted dark material surface wrapped behind `enableLiveBlur` config flag:
/// - `enableLiveBlur == true`: renders `.ultraThinMaterial` / `.thinMaterial` tinted dark for HyperOS glass feel.
/// - `enableLiveBlur == false`: falls back to flat semi-transparent `rgba` fill (zero blur shader overhead).
public struct HyperOSGlassSurface<S: Shape>: View {
    public let shape: S
    public let enableLiveBlur: Bool
    public let material: Material
    public let darkTintOpacity: Double
    public let fallbackColor: Color

    public init(
        shape: S,
        enableLiveBlur: Bool,
        material: Material = .ultraThinMaterial,
        darkTintOpacity: Double = 0.35,
        fallbackColor: Color = DesignTokens.Colors.surfaceFloating
    ) {
        self.shape = shape
        self.enableLiveBlur = enableLiveBlur
        self.material = material
        self.darkTintOpacity = darkTintOpacity
        self.fallbackColor = fallbackColor
    }

    public var body: some View {
        if enableLiveBlur {
            ZStack {
                shape.fill(material)
                shape.fill(Color.black.opacity(darkTintOpacity))
            }
        } else {
            shape.fill(fallbackColor)
        }
    }
}

/// Compatibility bridge forwarding theme lookups to `DesignTokens`.
public enum CamTheme {
    public static let canvasBlack = DesignTokens.Colors.canvasBlack
    public static let accentYellow = DesignTokens.Colors.accentActive
    public static let accentAmber = DesignTokens.Colors.accentAmber
    public static let recordRed = DesignTokens.Colors.recordRed
    public static let textPrimary = DesignTokens.Colors.textPrimary
    public static let textSecondary = DesignTokens.Colors.textSecondary
    public static let textMuted = DesignTokens.Colors.textMuted48
    public static let zoomCapsuleBg = DesignTokens.Colors.surfaceFloating
    public static let zoomCapsuleStroke = DesignTokens.Colors.operationFill12
    public static let capsuleDark = DesignTokens.Colors.capsuleTipBackground
    public static let operationPillBg = DesignTokens.Colors.operationFill12
    public static let topMenuSurface = DesignTokens.Colors.surfaceSheet
    public static let panelScrim = DesignTokens.Colors.proTrayScrim
    public static let pillHighlight = DesignTokens.Colors.hairlineWhite15
    public static let hairline = DesignTokens.Colors.hairlineWhite15
    public static let quickAnimation: Animation = DesignTokens.Motion.controlToggle
}
