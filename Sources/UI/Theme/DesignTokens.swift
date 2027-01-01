import CoreText
import SwiftUI
import UIKit

/// HyperOS Camera v1.1.0 Design Tokens (`code.json` + MiuiCamera.apk + MiSansLatinVF).
/// Zero SF Symbols; 100% iOS 16.5 compatible.
public enum DesignTokens {

    // MARK: - Colors (`code.json` theme.colors + MiuiCamera.apk)

    public enum Colors {
        /// `code.json` chromeBackground: #000000
        public static let canvasBlack = Color(red: 0.0, green: 0.0, blue: 0.0)

        /// `code.json` accentActive: #FFC107
        public static let accentActive = Color(red: 1.0, green: 0xC1 / 255.0, blue: 0x07 / 255.0)

        /// Alias kept for backward compatibility across views
        public static let accentYellow = accentActive

        /// ref: color/bottom_tip_selected_color (#FFB908)
        public static let accentAmber = Color(red: 1.0, green: 0.725, blue: 0.031)

        /// `code.json` shutterVideo: #FF1E1E
        public static let recordRed = Color(red: 1.0, green: 0x1E / 255.0, blue: 0x1E / 255.0)

        /// `code.json` textPrimary: #FFFFFF
        public static let textPrimary = Color.white

        /// `code.json` textSecondary: #B3B3B3
        public static let textSecondary = Color(red: 0xB3 / 255.0, green: 0xB3 / 255.0, blue: 0xB3 / 255.0)

        /// Mode carousel inactive text
        public static let modeInactiveText = Color.white.opacity(0.86)

        /// Muted text (#7AFFFFFF)
        public static let textMuted48 = Color.white.opacity(0.478)

        /// `code.json` gestureIndicator: #B0B0B0
        public static let gestureIndicator = Color(red: 0xB0 / 255.0, green: 0xB0 / 255.0, blue: 0xB0 / 255.0)

        /// `code.json` privacyDot: #00E676
        public static let privacyDot = Color(red: 0.0, green: 0xE6 / 255.0, blue: 0x76 / 255.0)

        /// `code.json` surfaceFloating: rgba(25, 25, 25, 0.55)
        public static let surfaceFloating = Color(red: 25.0 / 255.0, green: 25.0 / 255.0, blue: 25.0 / 255.0).opacity(0.55)

        /// `code.json` surfaceSheet: rgba(24, 24, 24, 0.92)
        public static let surfaceSheet = Color(red: 24.0 / 255.0, green: 24.0 / 255.0, blue: 24.0 / 255.0).opacity(0.92)

        /// `code.json` surfaceSheetTop: rgba(42, 42, 42, 0.85)
        public static let surfaceSheetTop = Color(red: 42.0 / 255.0, green: 42.0 / 255.0, blue: 42.0 / 255.0).opacity(0.85)

        /// `code.json` surfaceCircleBtn: #1A1A1A
        public static let surfaceCircleBtn = Color(red: 0x1A / 255.0, green: 0x1A / 255.0, blue: 0x1A / 255.0)

        public static let handleWhite30 = Color.white.opacity(0.302)
        public static let operationFill12 = Color.white.opacity(0.122)
        public static let hairlineWhite20 = Color.white.opacity(0.20)
        public static let hairlineWhite15 = Color.white.opacity(0.149)
        public static let scaleTickMinor = Color.white.opacity(0.50)
        public static let zoomCapsuleBackground = surfaceFloating
        public static let zoomActiveCircleFill = Color.black.opacity(0.239)
        public static let zoomDigitNormal = Color.white
        public static let zoomDigitOnLight = Color.black
        public static let capsuleTipBackground = Color.black.opacity(0.45)
        public static let proTrayScrim = Color.black.opacity(0.40)
        public static let modalScrim = Color.black.opacity(0.55)
        public static let miuixSurfaceContainer = Color(red: 0x24 / 255.0, green: 0x24 / 255.0, blue: 0x24 / 255.0)
        public static let miuixSurfaceContainerHigh = Color(red: 0x29 / 255.0, green: 0x29 / 255.0, blue: 0x29 / 255.0)
        public static let miuixOnSurface = Color(red: 0xF2 / 255.0, green: 0xF2 / 255.0, blue: 0xF2 / 255.0)
        public static let miuixOnSurfaceSecondary = Color.white.opacity(0.80)
        public static let miuixOnSurfaceSummary = Color.white.opacity(0.50)
        public static let topMenuSheetSurface = surfaceSheet
    }

    // MARK: - Radii (`code.json` theme.radius)

    public enum Radius {
        public static let thumbnail: CGFloat = 10.0
        public static let sheetTop: CGFloat = 28.0
        public static let quickSettingsCard: CGFloat = 24.0
    }

    // MARK: - Dimensions

    public enum TopBar {
        public static let iconBoxSize: CGFloat = 40.0
        public static let iconVisualSize: CGFloat = 24.0
        public static let itemSpacing: CGFloat = 8.0
        public static let horizontalPadding: CGFloat = 18.0
        public static let height: CGFloat = 44.0
        public static let statusStripHeight: CGFloat = 18.0
        public static let menuChevronSize: CGFloat = 26.0
        public static let countdownFontSize: CGFloat = 58.3
    }

    public enum TopMenu {
        public static let sheetBottomCornerRadius: CGFloat = Radius.quickSettingsCard
        public static let aspectRowHeight: CGFloat = 52.0
        public static let aspectSwitchHeight: CGFloat = 40.0
        public static let aspectSwitchHorizontalMargin: CGFloat = 30.0
        public static let aspectSwitchInset: CGFloat = 4.0
        public static let aspectSwitchFontSize: CGFloat = 14.0
        public static let tileHeight: CGFloat = 78.0
        public static let tileWidth: CGFloat = 72.0
        public static let tileIconCapsuleHeight: CGFloat = 44.0
        public static let tileLabelTopPadding: CGFloat = 8.0
        public static let tileLabelFontSize: CGFloat = 11.5
        public static let progressIndicatorWidth: CGFloat = 38.0
        public static let progressIndicatorHeight: CGFloat = 4.0
        public static let tileCornerRadius: CGFloat = 16.0
    }

    public enum ZoomPill {
        public static let containerHeight: CGFloat = 44.0
        public static let pillHeight: CGFloat = 36.0
        public static let activeCircleDiameter: CGFloat = 32.0
        public static let inactiveItemDiameter: CGFloat = 28.0
        public static let capsuleHorizontalPadding: CGFloat = 12.0
        public static let itemSpacing: CGFloat = 14.0
        public static let strokeWidth: CGFloat = 0.75
        public static let activeFontSize: CGFloat = 13.5
        public static let inactiveFontSize: CGFloat = 12.5
        public static let scrubTipFontSize: CGFloat = 15.0
        public static let sideActionDiameter: CGFloat = 38.0
    }

    public enum ModeBar {
        public static let fontSize: CGFloat = 14.5
        public static let rowHeight: CGFloat = 34.0
        public static let itemSpacing: CGFloat = 26.0
        public static let activeBarWidth: CGFloat = 18.0
        public static let activeBarHeight: CGFloat = 2.5
        public static let dragBarWidth: CGFloat = 34.0
        public static let dragBarHeight: CGFloat = 4.0
        public static let dragBarHitHeight: CGFloat = 14.0
        public static let cardArrowSize: CGFloat = 12.0
        public static let moreModesGridPadding: CGFloat = 20.0
        public static let moreModesTileRadius: CGFloat = 16.0
    }

    public enum BottomDock {
        public static let shutterContainerSize: CGFloat = 84.0
        public static let shutterOuterDiameter: CGFloat = 74.0
        public static let shutterRingLineWidth: CGFloat = 3.5
        public static let shutterInnerPhotoDiameter: CGFloat = 60.0
        public static let shutterInnerVideoDiameter: CGFloat = 58.0
        public static let shutterStopSquareSize: CGFloat = 26.0
        public static let shutterStopCornerRadius: CGFloat = 6.0
        public static let thumbnailOuterContainer: CGFloat = 56.0
        public static let thumbnailDiameter: CGFloat = 48.0
        public static let flipButtonDiameter: CGFloat = 48.0
        public static let flipGlyphSize: CGFloat = 30.0
        public static let horizontalPadding: CGFloat = 32.0
        public static let bottomSafeMargin: CGFloat = 6.0
    }

    public enum ProBar {
        public static let resetButtonSize: CGFloat = 36.0
        public static let resetButtonLeading: CGFloat = 8.0
        public static let valueFontSize: CGFloat = 13.0
        public static let keyFontSize: CGFloat = 11.0
        public static let itemVerticalInset: CGFloat = 7.5
        public static let itemTopMargin: CGFloat = 4.0
        public static let rulerTrayCornerRadius: CGFloat = 16.0
    }

    public enum FocusReticle {
        public static let reticleDiameter: CGFloat = 68.0
        public static let sunIconSize: CGFloat = 21.8
    }

    // MARK: - Typography (MiSans Latin VF)

    public enum Typography {
        public static let miSansPostScriptName = "MiSansLatinVF"

        public enum MiSansWeight: CGFloat {
            case regular  = 330.0
            case normal   = 400.0
            case medium   = 450.0
            case demibold = 520.0
            case semibold = 630.0
            case bold     = 700.0
        }

        public static func miSans(size: CGFloat, weight: MiSansWeight = .regular, monospacedDigits: Bool = false) -> Font {
            let uiFont = makeMiSansUIFont(size: size, weight: weight.rawValue)
            let base = Font(uiFont)
            return monospacedDigits ? base.monospacedDigit() : base
        }

        private static func makeMiSansUIFont(size: CGFloat, weight: CGFloat) -> UIFont {
            let wghtAxisKey = NSNumber(value: 0x7767_6874)
            let attrs: [UIFontDescriptor.AttributeName: Any] = [
                .name: miSansPostScriptName,
                UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [
                    wghtAxisKey: NSNumber(value: Double(weight))
                ]
            ]
            let desc = UIFontDescriptor(fontAttributes: attrs)
            let font = UIFont(descriptor: desc, size: size)
            if font.fontName.localizedCaseInsensitiveContains("MiSans") {
                return font
            }
            if let fallback = UIFont(name: miSansPostScriptName, size: size) {
                return fallback
            }
            return UIFont.systemFont(ofSize: size, weight: .medium)
        }

        public static let modeActive   = miSans(size: ModeBar.fontSize, weight: .semibold)
        public static let modeInactive = miSans(size: ModeBar.fontSize, weight: .medium)
        public static let zoomActive   = miSans(size: ZoomPill.activeFontSize, weight: .semibold, monospacedDigits: true)
        public static let zoomInactive = miSans(size: ZoomPill.inactiveFontSize, weight: .medium, monospacedDigits: true)
        public static let zoomScrubTip = miSans(size: ZoomPill.scrubTipFontSize, weight: .semibold, monospacedDigits: true)
        public static let proValue     = miSans(size: ProBar.valueFontSize, weight: .medium, monospacedDigits: true)
        public static let proKey       = miSans(size: ProBar.keyFontSize, weight: .normal)
        public static let proAutoTag   = miSans(size: 8.5, weight: .bold)
        public static let topMenuSwitch = miSans(size: TopMenu.aspectSwitchFontSize, weight: .medium)
        public static let topMenuTile   = miSans(size: TopMenu.tileLabelFontSize, weight: .medium)
        public static let countdown     = miSans(size: TopBar.countdownFontSize, weight: .semibold, monospacedDigits: true)
        public static let timerBadge    = miSans(size: 13.0, weight: .semibold, monospacedDigits: true)
    }

    // MARK: - Motion / Snappy HyperOS Springs

    public enum Motion {
        public static let zoomSnap: Animation = .spring(response: 0.160, dampingFraction: 0.88)
        public static let shutterPress: Animation = .spring(response: 0.200, dampingFraction: 0.72)
        public static let controlToggle: Animation = .spring(response: 0.250, dampingFraction: 0.92)
        public static let sheetEnter: Animation = .spring(response: 0.300, dampingFraction: 0.84)
        public static let sheetExit: Animation = .spring(response: 0.280, dampingFraction: 0.95)
        public static let settling: Animation = .spring(response: 0.320, dampingFraction: 0.94)
    }

    // MARK: - Extracted Asset Catalog Icon Names

    public enum Icons {
        public static let flashOff    = "cam_flash_off"
        public static let flashAuto   = "cam_flash_auto"
        public static let flashOn     = "cam_flash_on"
        public static let flashTorch  = "cam_flash_torch"
        public static let hdrOff      = "cam_hdr_off"
        public static let hdrAuto     = "cam_hdr_auto"
        public static let hdrOn       = "cam_hdr_on"
        public static let aiOff       = "cam_ai_off"
        public static let aiOn        = "cam_ai_on"
        public static let timerOff    = "cam_timer_off"
        public static let timer3s     = "cam_timer_3s"
        public static let timer5s     = "cam_timer_5s"
        public static let timer10s    = "cam_timer_10s"
        public static let menuChevron = "cam_menu_chevron"
        public static let macro       = "cam_macro"
        public static let filter      = "cam_filter"
        public static let settings    = "cam_settings"
        public static let gridOn      = "cam_grid_on"
        public static let gridOff     = "cam_grid_off"
        public static let raw         = "cam_raw"
        public static let proReset    = "cam_pro_reset"
        public static let focusSun    = "cam_focus_sun"
        public static let panoArrow   = "cam_pano_arrow"
        public static let flipCamera  = "cam_flip"
        public static let gallery     = "cam_gallery"
        public static let recPause    = "cam_rec_pause"
        public static let recPlay     = "cam_rec_play"
        public static let modePro      = "cam_mode_pro"
        public static let modeVideo    = "cam_mode_video"
        public static let modePhoto    = "cam_mode_photo"
        public static let modePortrait = "cam_mode_portrait"
        public static let modeNight    = "cam_mode_night"
        public static let mode108MP    = "cam_mode_108mp"
        public static let modePano     = "cam_mode_pano"
        public static let modeDoc      = "cam_mode_doc"
    }
}
