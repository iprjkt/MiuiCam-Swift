import SwiftUI

/// Reusable template-tinted vector icon view backed exclusively by extracted HyperOS PDF assets
/// in `Sources/Resources/Assets.xcassets/CameraIcons` (zero SF Symbols).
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

/// Compatibility bridge forwarding theme lookups to `DesignTokens` (single source of truth).
public enum CamTheme {
    public static let canvasBlack = DesignTokens.Colors.canvasBlack
    public static let accentYellow = DesignTokens.Colors.accentYellow
    public static let accentAmber = DesignTokens.Colors.accentAmber
    public static let recordRed = DesignTokens.Colors.recordRed
    public static let textPrimary = DesignTokens.Colors.textPrimary
    public static let textSecondary = DesignTokens.Colors.modeInactiveText
    public static let textMuted = DesignTokens.Colors.textMuted48
    public static let zoomCapsuleBg = DesignTokens.Colors.zoomCapsuleBackground
    public static let zoomCapsuleStroke = DesignTokens.Colors.operationFill12
    public static let capsuleDark = DesignTokens.Colors.capsuleTipBackground
    public static let operationPillBg = DesignTokens.Colors.operationFill12
    public static let topMenuSurface = DesignTokens.Colors.topMenuSheetSurface
    public static let panelScrim = DesignTokens.Colors.proTrayScrim
    public static let pillHighlight = DesignTokens.Colors.hairlineWhite15
    public static let hairline = DesignTokens.Colors.hairlineWhite15
    public static let quickAnimation: Animation = DesignTokens.Motion.controlToggle
}
