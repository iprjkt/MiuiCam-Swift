import CoreText
import SwiftUI
import UIKit

/// HyperOS Camera v1.1.0 Design Tokens (`code.json` + unpacked `MiuiCamera.apk` + `MiSansLatinVF`).
/// Zero SF Symbols; 100% iOS 16.5 compatible.
public enum DesignTokens {

    /// Global config flag for live `.ultraThinMaterial`/`.thinMaterial` frosted blur vs flat `rgba` fallback.
    public enum Effects {
        public static let defaultEnableLiveBlur: Bool = true
    }

    // MARK: - Colors (`code.json` theme.colors + MiuiCamera.apk)

    public enum Colors {
        public static let canvasBlack = Color(red: 0.0, green: 0.0, blue: 0.0)
        public static let accentActive = Color(red: 1.0, green: 0xC1 / 255.0, blue: 0x07 / 255.0)
        public static let accentYellow = accentActive
        public static let accentAmber = Color(red: 1.0, green: 0.725, blue: 0.031)
        public static let recordRed = Color(red: 1.0, green: 0x1E / 255.0, blue: 0x1E / 255.0)
        public static let textPrimary = Color.white
        public static let textSecondary = Color(red: 0xB3 / 255.0, green: 0xB3 / 255.0, blue: 0xB3 / 255.0)
        public static let modeInactiveText = Color.white.opacity(0.86)
        public static let textMuted48 = Color.white.opacity(0.478)
        public static let gestureIndicator = Color(red: 0xB0 / 255.0, green: 0xB0 / 255.0, blue: 0xB0 / 255.0)
        public static let privacyDot = Color(red: 0.0, green: 0xE6 / 255.0, blue: 0x76 / 255.0)
        public static let surfaceFloating = Color(red: 25.0 / 255.0, green: 25.0 / 255.0, blue: 25.0 / 255.0).opacity(0.55)
        public static let surfaceSheet = Color(red: 24.0 / 255.0, green: 24.0 / 255.0, blue: 24.0 / 255.0).opacity(0.92)
        public static let surfaceSheetTop = Color(red: 42.0 / 255.0, green: 42.0 / 255.0, blue: 42.0 / 255.0).opacity(0.85)
        public static let surfaceCircleBtn = Color(red: 0x1A / 255.0, green: 0x1A / 255.0, blue: 0x1A / 255.0)
        public static let sheetCircleTile = Color.black.opacity(0.36)
        public static let handleWhite30 = Color.white.opacity(0.302)
        public static let operationFill12 = Color.white.opacity(0.122)
        public static let hairlineWhite20 = Color.white.opacity(0.20)
        public static let hairlineWhite15 = Color.white.opacity(0.149)
        public static let scaleTickMinor = Color.white.opacity(0.48)
        public static let zoomCapsuleBackground = surfaceFloating
        public static let zoomActiveCircleFill = Color.black.opacity(0.28)
        public static let zoomDigitNormal = Color.white
        public static let zoomDigitOnLight = Color.black
        public static let capsuleTipBackground = Color.black.opacity(0.45)
        public static let proTrayScrim = Color.black.opacity(0.42)
        public static let modalScrim = Color.black.opacity(0.45)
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
        public static let statusStripHeight: CGFloat = 16.0
        public static let menuChevronSize: CGFloat = 26.0
        public static let countdownFontSize: CGFloat = 58.3
    }

    public enum TopMenu {
        public static let sheetBottomCornerRadius: CGFloat = Radius.quickSettingsCard
        public static let tileCircleSize: CGFloat = 56.0
        public static let tileLabelFontSize: CGFloat = 12.0
    }

    public enum ZoomPill {
        public static let containerHeight: CGFloat = 44.0
        public static let pillHeight: CGFloat = 36.0
        public static let activeCircleDiameter: CGFloat = 32.0
        public static let inactiveItemDiameter: CGFloat = 28.0
        public static let capsuleHorizontalPadding: CGFloat = 6.0
        public static let itemSpacing: CGFloat = 8.0
        public static let activeFontSize: CGFloat = 13.5
        public static let inactiveFontSize: CGFloat = 12.5
        public static let scrubTipFontSize: CGFloat = 14.5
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
        public static let moreModesGridPadding: CGFloat = 20.0
    }

    public enum BottomDock {
        public static let shutterContainerSize: CGFloat = 82.0
        public static let shutterOuterDiameter: CGFloat = 72.0
        public static let shutterRingLineWidth: CGFloat = 3.5
        public static let shutterInnerPhotoDiameter: CGFloat = 58.0
        public static let shutterInnerVideoDiameter: CGFloat = 58.0
        public static let shutterStopSquareSize: CGFloat = 26.0
        public static let shutterStopCornerRadius: CGFloat = 6.0
        public static let thumbnailOuterContainer: CGFloat = 56.0
        public static let thumbnailDiameter: CGFloat = 48.0
        public static let flipButtonDiameter: CGFloat = 48.0
        public static let flipGlyphSize: CGFloat = 30.0
        public static let horizontalPadding: CGFloat = 32.0
        public static let bottomSafeMargin: CGFloat = 10.0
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
        public static let reticleDiameter: CGFloat = 66.0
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
        public static let topMenuTile  = miSans(size: TopMenu.tileLabelFontSize, weight: .medium)
        public static let countdown    = miSans(size: TopBar.countdownFontSize, weight: .semibold, monospacedDigits: true)
        public static let timerBadge   = miSans(size: 13.0, weight: .semibold, monospacedDigits: true)
    }

    // MARK: - Motion / HyperOS Spring & Transition Curves

    public enum Motion {
        public static let zoomSnap: Animation = .spring(response: 0.260, dampingFraction: 0.88)
        public static let shutterPress: Animation = .spring(response: 0.200, dampingFraction: 0.72)
        public static let shutterColorMorph: Animation = .easeInOut(duration: 0.25)
        public static let aspectRatioMorph: Animation = .spring(response: 0.35, dampingFraction: 0.85)
        public static let blurReveal: Animation = .easeOut(duration: 0.25)
        public static let controlToggle: Animation = .spring(response: 0.250, dampingFraction: 0.92)
        public static let sheetEnter: Animation = .spring(response: 0.300, dampingFraction: 0.84)
        public static let sheetExit: Animation = .spring(response: 0.280, dampingFraction: 0.95)
        public static let settling: Animation = .spring(response: 0.35, dampingFraction: 0.85)
    }

    // MARK: - Authentic Extracted MiuiCamera APK Icons (`Assets.xcassets/CameraIcons`)

    public enum Icons {
        // Top Bar
        public static let flashOff    = "cam_flash_off"
        public static let flashAuto   = "cam_flash_auto"
        public static let flashOn     = "cam_flash_on"
        public static let flashTorch  = "cam_flash_torch"
        public static let menuChevron = "cam_menu_chevron"

        // Viewfinder Floating Controls
        public static let ev          = "cam_ev"            // ic_config_street_ev_cv.xml
        public static let glens       = "cam_glens"         // ic_config_ai_glens_outer_mm.xml
        public static let filter      = "cam_filter"        // ic_filter_input_mm.xml
        public static let beautyOff   = "cam_beauty_off"    // ic_beauty_off_new.xml

        // Quick Settings Floating Card
        public static let hdrOff      = "cam_hdr_off"
        public static let hdrAuto     = "cam_hdr_auto"
        public static let hdrOn       = "cam_hdr_on"
        public static let aiOff       = "cam_ai_off"
        public static let aiOn        = "cam_ai_on"
        public static let ratio3_4    = "cam_ratio_3_4"     // ic_top_config_aspect_ratio_3_4.xml
        public static let ratio9_16   = "cam_ratio_9_16"    // ic_top_config_aspect_ratio_9_16.xml
        public static let ratio1_1    = "cam_ratio_1_1"     // ic_top_config_aspect_ratio_1_1.xml
        public static let ratioFull   = "cam_ratio_full"    // ic_top_config_aspect_ratio_full.xml
        public static let timerOff    = "cam_timer_off"
        public static let timer3s     = "cam_timer_3s"
        public static let timer5s     = "cam_timer_5s"
        public static let timer10s    = "cam_timer_10s"
        public static let timedBurst  = "cam_timed_burst"   // ic_top_config_timer_burst.xml
        public static let tiltOff     = "cam_tilt_off"      // ic_vector_config_tilt_off_mm.xml
        public static let tiltOn      = "cam_tilt_on"       // ic_vector_config_tilt_on_mm.xml
        public static let watermark   = "cam_watermark"     // ic_watermark_top_icon_regular_simple.xml
        public static let livePhoto   = "cam_live_photo"    // ic_motionphoto.xml
        public static let macro       = "cam_macro"         // ic_top_config_macro.xml
        public static let settings    = "cam_settings"      // ic_vector_config_extra_setting_top.xml

        // Other Controls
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

        // More Modes Sheet
        public static let modePro         = "cam_mode_pro"          // ic_mode_pro_cv.xml
        public static let modeVideo       = "cam_mode_video"        // ic_mode_video_cv.xml
        public static let modePhoto       = "cam_mode_photo"        // ic_mode_capture_cv.xml
        public static let modePortrait    = "cam_mode_portrait"     // ic_mode_portrait_cv.xml
        public static let modeNight       = "cam_mode_night"        // ic_mode_night_cv.xml
        public static let mode108MP       = "cam_mode_108mp"        // ic_mode_pixel.xml
        public static let modePano        = "cam_mode_pano"         // ic_mode_panorama_cv.xml
        public static let modeDoc         = "cam_mode_doc"          // ic_mode_doc_cv.xml
        public static let modeSlowMo      = "cam_mode_slow_mo"      // ic_mode_slow_motion_cv.xml
        public static let modeTimelapse   = "cam_mode_timelapse"    // ic_mode_time_lapse_cv.xml
        public static let modeDualVideo   = "cam_mode_dual_video"   // ic_mode_dual_video_cv.xml
        public static let modeLongExp     = "cam_mode_long_exp"     // ic_mode_ambilight_cv.xml
        public static let modeAIWatermark = "cam_mode_ai_watermark" // ic_mode_more_ai_watermark_cv.xml
        public static let modeEdit        = "cam_mode_edit"         // ic_mode_edit_mm.xml
        public static let modeDownload    = "cam_mode_download"     // ic_vector_mode_download.xml
    }
}
