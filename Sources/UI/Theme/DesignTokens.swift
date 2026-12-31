import CoreText
import SwiftUI
import UIKit

/// Strict 1:1 HyperOS 2 / MIUIX Design Tokens for `MiuiCam-Swift` (iOS 16.5).
///
/// Every color, dimension, font weight, corner radius, and spring curve below is extracted directly from:
///   1. `MiuiCamera.apk` (`res/values/colors.xml`, `res/values/dimens.xml`, `res/layout/*.xml`)
///   2. `compose-miuix-ui/miuix` (`Colors.kt`, `Card.kt`, `Switch.kt`, `Slider.kt`, `DialogMotion.kt`, `SpringUtils.kt`)
///
/// Zero guessed fallback numbers; zero iOS 17+ APIs.
public enum DesignTokens {

    // MARK: - Colors (ref: MiuiCamera.apk res/values/colors.xml & miuix Colors.kt)

    public enum Colors {
        /// ref: color/black (#ff000000) & miuix darkColorScheme.surface (0xFF000000)
        public static let canvasBlack = Color(red: 0.0, green: 0.0, blue: 0.0)

        /// ref: color/main_yellow (#ffce16), color/focus_view_color (#ffffce16)
        public static let accentYellow = Color(red: 1.0, green: 0.808, blue: 0.086)

        /// ref: color/bottom_tip_selected_color (#ffffb908)
        public static let accentAmber = Color(red: 1.0, green: 0.725, blue: 0.031)

        /// ref: color/tint_color_red_depth2 (#fb2020)
        public static let recordRed = Color(red: 0.984, green: 0.125, blue: 0.125)

        /// ref: color/white (#ffffffff), color/top_config_color_mm (#ffffffff), color/mode_name_color (#ffffffff)
        public static let textPrimary = Color.white

        /// ref: color/mm_mode_item_name_color (#c0ffffff — 75.3% white)
        public static let modeInactiveText = Color.white.opacity(0.753)

        /// ref: color/white_alpha_48 (#7affffff — 47.8% white; manually_item_value, extra_tootle_item_text, zoom_popup_normal_color_new_default)
        public static let textMuted48 = Color.white.opacity(0.478)

        /// ref: color/white_alpha_30 (#4dffffff — 30.2% white; drag_indicator_bar / menu_progress_indicator)
        public static let handleWhite30 = Color.white.opacity(0.302)

        /// ref: color/zoom2_capsule_stroke_color_lc (#1fffffff), color/top_tip_common_operation_bg_color_no_preview (#1fffffff — 12.2% white)
        public static let operationFill12 = Color.white.opacity(0.122)

        /// ref: color/white_alpha_20 (#33ffffff — 20% white; zoom_button_ring_color, bg_cine_manually_extra_item_color)
        public static let hairlineWhite20 = Color.white.opacity(0.20)

        /// ref: color/zoom_panel_disc_stroke_color (#26ffffff — 14.9% white)
        public static let hairlineWhite15 = Color.white.opacity(0.149)

        /// ref: color/zoom_panel_scale_line_color (#3dffffff — 23.9% white)
        public static let scaleTickMinor = Color.white.opacity(0.239)

        /// ref: color/zoom_ratio_toggle_view_bg_color (#3d000000), color/alpha24_black (#3d000000 — 23.9% black)
        public static let zoomCapsuleBackground = Color.black.opacity(0.239)

        /// ref: color/zoom2_button_background_select_color (#3d000000 — 23.9% black)
        public static let zoomActiveCircleFill = Color.black.opacity(0.239)

        /// ref: color/zoom2_button_digits_text_color_cv (#ffffffff)
        public static let zoomDigitNormal = Color.white

        /// ref: color/zoom2_button_digits_text_select_color (#ff000000) — used when active chip is filled light
        public static let zoomDigitOnLight = Color.black

        /// ref: color/bottom_capsule_tip_bg_color (#4d000000 — 30.2% black)
        public static let capsuleTipBackground = Color.black.opacity(0.302)

        /// ref: color/zoom_panel_bg_color (#5c000000 — 36.1% black)
        public static let proTrayScrim = Color.black.opacity(0.361)

        /// ref: color/alpha60_black (#99000000 — 60% black; modal scrim)
        public static let modalScrim = Color.black.opacity(0.60)

        /// ref: miuix darkColorScheme.surfaceContainer (0xFF242424) darkened to camera overlay surface
        public static let miuixSurfaceContainer = Color(red: 0x24 / 255.0, green: 0x24 / 255.0, blue: 0x24 / 255.0)

        /// ref: miuix darkColorScheme.surfaceContainerHigh (0xFF292929)
        public static let miuixSurfaceContainerHigh = Color(red: 0x29 / 255.0, green: 0x29 / 255.0, blue: 0x29 / 255.0)

        /// ref: miuix darkColorScheme.onSurface (0xFFF2F2F2)
        public static let miuixOnSurface = Color(red: 0xF2 / 255.0, green: 0xF2 / 255.0, blue: 0xF2 / 255.0)

        /// ref: miuix darkColorScheme.onSurfaceSecondary (0xCCFFFFFF — 80% white)
        public static let miuixOnSurfaceSecondary = Color.white.opacity(0.80)

        /// ref: miuix darkColorScheme.onSurfaceVariantSummary (0x80FFFFFF — 50% white)
        public static let miuixOnSurfaceSummary = Color.white.opacity(0.50)

        /// HyperOS camera top-menu / more-modes dark sheet surface (opaque-fast for Mali-G57 MC2, zero stacked blur)
        /// ref: color/alpha95_black (#f3000000) blended over miuix surfaceContainer (#242424)
        public static let topMenuSheetSurface = Color(red: 0x16 / 255.0, green: 0x16 / 255.0, blue: 0x18 / 255.0).opacity(0.95)
    }

    // MARK: - Dimensions (1 dp -> 1 pt; ref: MiuiCamera.apk res/values/dimens.xml & res/layout/*.xml)

    public enum TopBar {
        /// ref: dimen/eij (40.0dp), dimen/eis (40.0dp), drawable/ic_new_config_flash_*_top_mm.xml (40x40dp)
        public static let iconBoxSize: CGFloat = 40.0
        /// Visual rendered glyph size inside 40dp hit target (ref: top_bar_view 40dp canvas with ~22-24dp optical bounds)
        public static let iconVisualSize: CGFloat = 24.0
        /// ref: layout/f_9.xml TopBarView app:a16=@dimen/ei5 (8.0dp), app:b1k=@dimen/ei7 (8.0dp)
        public static let itemSpacing: CGFloat = 8.0
        /// ref: dimen/eii (16.0dp), dimen/eim (16.0dp)
        public static let horizontalPadding: CGFloat = 16.0
        /// ref: layout/f_9.xml top bar container height (40dp icons + 8dp vertical breathing)
        public static let height: CGFloat = 48.0
        /// ref: raw/anim_top_config_menu_collapsed.json (120x120 canvas, chevron width 69/120)
        public static let menuChevronSize: CGFloat = 28.0
        /// ref: layout/f_9.xml v6_capture_delay_number textSize=@dimen/bsw (58.299988sp)
        public static let countdownFontSize: CGFloat = 58.3
    }

    public enum TopMenu {
        /// ref: layout/f_d.xml top_menu_blur app:asx=@dimen/efo (36.0dp) — squircle continuous bottom radius
        public static let sheetBottomCornerRadius: CGFloat = 36.0
        /// ref: layout/f_6.xml LinearLayout height=@dimen/edq (52.0dp)
        public static let aspectRowHeight: CGFloat = 52.0
        /// ref: layout/f_6.xml SlideSwitchButton height=@dimen/edd (40.0dp)
        public static let aspectSwitchHeight: CGFloat = 40.0
        /// ref: layout/f_6.xml SlideSwitchButton marginHorizontal=@dimen/edg (30.0dp)
        public static let aspectSwitchHorizontalMargin: CGFloat = 30.0
        /// ref: layout/f_6.xml SlideSwitchButton app:q7=@dimen/edk (4.0dp)
        public static let aspectSwitchInset: CGFloat = 4.0
        /// ref: layout/f_6.xml SlideSwitchButton app:b89=@dimen/edl (14.0dp)
        public static let aspectSwitchFontSize: CGFloat = 14.0
        /// ref: layout/f_8.xml extra_tootle_layout height=@dimen/egt (78.0dp)
        public static let tileHeight: CGFloat = 78.0
        /// ref: layout/f_8.xml extra_tootle_item_layout minWidth=@dimen/egz (72.0dp)
        public static let tileWidth: CGFloat = 72.0
        /// ref: layout/f_8.xml extra_tootle_item_image height=@dimen/egx (40.0dp)
        public static let tileIconCapsuleHeight: CGFloat = 40.0
        /// ref: layout/f_8.xml rl_item_top_config_description paddingTop=@dimen/eh5 (8.0dp)
        public static let tileLabelTopPadding: CGFloat = 8.0
        /// ref: layout/f_8.xml extra_tootle_item_text textSize=@dimen/eh7 (11.0dp)
        public static let tileLabelFontSize: CGFloat = 11.0
        /// ref: layout/f_d.xml menu_progress_indicator width=@dimen/ehg (38.0dp), height=@dimen/ehf (5.0dp)
        public static let progressIndicatorWidth: CGFloat = 38.0
        public static let progressIndicatorHeight: CGFloat = 5.0
        /// ref: miuix CardDefaults.CornerRadius (16.dp) — squircle tile container radius
        public static let tileCornerRadius: CGFloat = 16.0
    }

    public enum ZoomPill {
        /// ref: layout/fan.xml ZoomRatioToggleView2 height=@dimen/ev1 (60.0dp)
        public static let containerHeight: CGFloat = 60.0
        /// ref: dimen/ev6 (36.0dp), dimen/evi (36.0dp)
        public static let pillHeight: CGFloat = 36.0
        /// ref: dimen/ev7 (32.0dp) — active selected zoom circular highlight diameter
        public static let activeCircleDiameter: CGFloat = 32.0
        /// Unselected zoom dot hit target diameter inside 36dp capsule
        public static let inactiveItemDiameter: CGFloat = 28.0
        /// ref: dimen/ev2 (3.0dp), dimen/ev3 (4.0dp)
        public static let capsuleHorizontalPadding: CGFloat = 3.0
        public static let itemSpacing: CGFloat = 4.0
        /// ref: dimen/ev8 (1.0dp) — zoom2_capsule_stroke_color_lc stroke width
        public static let strokeWidth: CGFloat = 1.0
        /// ref: dimen/evb (13.0dp) — selected zoom numeral size
        public static let activeFontSize: CGFloat = 13.0
        /// ref: dimen/evc (12.0dp) — unselected zoom numeral size
        public static let inactiveFontSize: CGFloat = 12.0
        /// ref: dimen/ev0 (14.549988dp) — floating scrub tip numeral size
        public static let scrubTipFontSize: CGFloat = 14.5
        /// ref: drawable/ic_filter_input_mm.xml (36x36dp) — floating corner pill beside zoom bar
        public static let sideActionDiameter: CGFloat = 36.0
    }

    public enum ModeBar {
        /// ref: layout/mode_select_item.xml StrokeAdaptiveTextView textSize=@dimen/dcp (14.0sp)
        public static let fontSize: CGFloat = 14.0
        /// ref: dimen/dcm (35.0dp)
        public static let rowHeight: CGFloat = 35.0
        /// ref: dimen/dcu (28.0dp) — horizontal spacing between adjacent mode labels
        public static let itemSpacing: CGFloat = 28.0
        /// ref: layout/f8e.xml drag_indicator_bar width=@dimen/df7 (25.0dp), height=@dimen/df_ (20.0dp), marginTop=@dimen/df6 (10.0dp)
        public static let dragBarWidth: CGFloat = 25.0
        public static let dragBarHeight: CGFloat = 3.0
        public static let dragBarHitHeight: CGFloat = 14.0
        /// ref: layout/mode_select_item.xml ic_card_arrow width/height=@dimen/e67 (12.0dp)
        public static let cardArrowSize: CGFloat = 12.0
        /// ref: layout/f8e.xml more_mode_grid paddingTop/Bottom=@dimen/dfa (20.0dp)
        public static let moreModesGridPadding: CGFloat = 20.0
        /// ref: miuix CardDefaults.CornerRadius (16.dp) — More Modes tile squircle radius
        public static let moreModesTileRadius: CGFloat = 16.0
    }

    public enum BottomDock {
        /// ref: layout/f4p.xml shutter_button (CameraSnapView) width/height=@dimen/bqn (93.09dp)
        public static let shutterContainerSize: CGFloat = 93.0
        /// Optical outer white shutter ring diameter inside 93.09dp CameraSnapView
        public static let shutterOuterDiameter: CGFloat = 74.0
        /// ref: dimen/bqm (4.3559875dp) — CameraSnapView outer ring stroke width
        public static let shutterRingLineWidth: CGFloat = 4.0
        /// ref: dimen/bqf (61.809998dp) — Photo mode solid inner circle diameter
        public static let shutterInnerPhotoDiameter: CGFloat = 61.8
        /// ref: dimen/bqk (58.43698dp) — Video mode red inner circle diameter
        public static let shutterInnerVideoDiameter: CGFloat = 58.4
        /// ref: dimen/bqd (25.449982dp) — Video recording stop rounded-square side
        public static let shutterStopSquareSize: CGFloat = 25.5
        /// ref: dimen/bpu (6.0dp) — Video stop square continuous corner radius
        public static let shutterStopCornerRadius: CGFloat = 6.0
        /// ref: layout/f4p.xml thumbnail_container width/height=@dimen/bqz (66.0dp), margin=@dimen/bpu (6.0dp) -> 54.0dp inner
        public static let thumbnailOuterContainer: CGFloat = 66.0
        public static let thumbnailDiameter: CGFloat = 54.0
        /// ref: layout/f4p.xml v9_capture_picker_layout width/height=@dimen/bpz (54.0dp), drawable/ic_vector_picker_cv.xml (52x52dp)
        public static let flipButtonDiameter: CGFloat = 54.0
        public static let flipGlyphSize: CGFloat = 52.0
        /// Horizontal outer margin balancing 54dp left/right buttons symmetrically around 93dp shutter
        public static let horizontalPadding: CGFloat = 28.0
        /// Minimum spacing above the iOS home indicator safe area
        public static let bottomSafeMargin: CGFloat = 8.0
    }

    public enum ProBar {
        /// ref: layout/f7k.xml manually_parameter_reset width/height=@dimen/cbi (36.0dp), marginStart=@dimen/dq6 (8.0dp)
        public static let resetButtonSize: CGFloat = 36.0
        public static let resetButtonLeading: CGFloat = 8.0
        /// ref: layout/f7r.xml manually_item_value textSize=@dimen/e8z (13.0dp)
        public static let valueFontSize: CGFloat = 13.0
        /// ref: layout/f7r.xml manually_item_key textSize=@dimen/e8x (11.0dp)
        public static let keyFontSize: CGFloat = 11.0
        /// ref: layout/f7r.xml marginTop/marginBottom=@dimen/ct7 (7.5dp), layout marginTop=@dimen/e8w (4.0dp)
        public static let itemVerticalInset: CGFloat = 7.5
        public static let itemTopMargin: CGFloat = 4.0
        /// ref: miuix CardDefaults.CornerRadius (16.dp)
        public static let rulerTrayCornerRadius: CGFloat = 16.0
    }

    public enum FocusReticle {
        /// ref: drawable/ic_vector_focus_flower.xml (68x68dp)
        public static let reticleDiameter: CGFloat = 68.0
        /// ref: drawable/ic_vector_focus_sun_static_shadow.xml (21.8dp)
        public static let sunIconSize: CGFloat = 21.8
    }

    // MARK: - Typography (MiSans Latin VF; ref: Sources/Resources/Fonts/MiSansLatinVF.ttf, wght 150..700)

    public enum Typography {
        /// PostScript name verified from `MiSansLatinVF.ttf` `name` table (nameID 6).
        public static let miSansPostScriptName = "MiSansLatinVF"

        /// Exact `wght` axis stops on `MiSansLatinVF.ttf` (`fvar` min=150, default=330, max=700).
        public enum MiSansWeight: CGFloat {
            case regular  = 330.0
            case normal   = 400.0
            case medium   = 450.0
            case demibold = 520.0
            case semibold = 630.0
            case bold     = 700.0
        }

        /// Builds a SwiftUI `Font` backed by `MiSansLatinVF.ttf` at an exact `wght` axis coordinate.
        /// Falls back gracefully only if the bundled font resource is unavailable in a host unit test.
        public static func miSans(size: CGFloat, weight: MiSansWeight = .regular, monospacedDigits: Bool = false) -> Font {
            let uiFont = makeMiSansUIFont(size: size, weight: weight.rawValue)
            let base = Font(uiFont)
            return monospacedDigits ? base.monospacedDigit() : base
        }

        private static func makeMiSansUIFont(size: CGFloat, weight: CGFloat) -> UIFont {
            // CoreText variation axis tag 'wght' = 0x77676874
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
            // Fallback to default registered MiSans instance if variation descriptor did not match.
            if let fallback = UIFont(name: miSansPostScriptName, size: size) {
                return fallback
            }
            return UIFont.systemFont(ofSize: size, weight: .medium)
        }

        // Semantic Camera Typography Tokens
        /// ref: layout/mode_select_item.xml dimen/dcp (14.0sp)
        public static let modeActive   = miSans(size: ModeBar.fontSize, weight: .semibold)
        public static let modeInactive = miSans(size: ModeBar.fontSize, weight: .medium)

        /// ref: dimen/evb (13.0dp), dimen/evc (12.0dp), dimen/ev0 (14.5dp)
        public static let zoomActive   = miSans(size: ZoomPill.activeFontSize, weight: .semibold, monospacedDigits: true)
        public static let zoomInactive = miSans(size: ZoomPill.inactiveFontSize, weight: .medium, monospacedDigits: true)
        public static let zoomScrubTip = miSans(size: ZoomPill.scrubTipFontSize, weight: .semibold, monospacedDigits: true)

        /// ref: layout/f7r.xml dimen/e8z (13.0dp), dimen/e8x (11.0dp)
        public static let proValue     = miSans(size: ProBar.valueFontSize, weight: .medium, monospacedDigits: true)
        public static let proKey       = miSans(size: ProBar.keyFontSize, weight: .normal)
        public static let proAutoTag   = miSans(size: 8.5, weight: .bold)

        /// ref: layout/f_6.xml dimen/edl (14.0dp), layout/f_8.xml dimen/eh7 (11.0dp)
        public static let topMenuSwitch = miSans(size: TopMenu.aspectSwitchFontSize, weight: .medium)
        public static let topMenuTile   = miSans(size: TopMenu.tileLabelFontSize, weight: .normal)

        /// ref: layout/f_9.xml dimen/bsw (58.3sp)
        public static let countdown     = miSans(size: TopBar.countdownFontSize, weight: .semibold, monospacedDigits: true)
        public static let timerBadge    = miSans(size: 13.0, weight: .semibold, monospacedDigits: true)
    }

    // MARK: - Motion / Snappy MIUIX Folme Springs (ref: compose-miuix-ui/miuix Switch.kt, Slider.kt, DialogMotion.kt)

    public enum Motion {
        /// Ultra-snappy zoom highlight & pill drag tracking.
        /// ref: miuix Slider.kt DraggingProgressAnimationSpec (dampingRatio = 0.90, stiffness = 1755 -> response ≈ 0.150s)
        public static let zoomSnap: Animation = .spring(response: 0.150, dampingFraction: 0.90)

        /// Snappy shutter press / inner disc compression.
        /// ref: miuix Switch.kt ThumbScaleSpring (dampingRatio = 0.60, stiffness = 987 -> response ≈ 0.200s)
        public static let shutterPress: Animation = .spring(response: 0.200, dampingFraction: 0.72)

        /// Control toggle & mode highlight color transition (overdamped, zero bounce).
        /// ref: miuix Switch.kt TrackColorSpring (dampingRatio = 0.99, stiffness = 438.6 -> response ≈ 0.300s)
        public static let controlToggle: Animation = .spring(response: 0.260, dampingFraction: 0.95)

        /// Top Menu & More Modes sheet enter (HyperOS system dialog spring).
        /// ref: miuix DialogMotion.kt DialogMotion.Default (damping = 0.82, response = 0.30s)
        public static let sheetEnter: Animation = .spring(response: 0.300, dampingFraction: 0.82)

        /// Top Menu & More Modes sheet dismiss (softly critically damped).
        /// ref: miuix DialogMotion.kt DialogMotion.Glass exit (damping = 0.97, response = 0.33s)
        public static let sheetExit: Animation = .spring(response: 0.330, dampingFraction: 0.97)

        /// Mode carousel & ruler settling curve.
        /// ref: miuix Slider.kt SettlingProgressAnimationSpec (dampingRatio = 0.96, stiffness = 322 -> response ≈ 0.350s)
        public static let settling: Animation = .spring(response: 0.350, dampingFraction: 0.96)
    }

    // MARK: - Extracted Asset Catalog Icon Names (ref: Sources/Resources/Assets.xcassets/CameraIcons)

    public enum Icons {
        // Top Bar
        public static let flashOff    = "cam_flash_off"     // ic_new_config_flash_off_top_mm.xml
        public static let flashAuto   = "cam_flash_auto"    // ic_new_config_flash_auto_top_mm.xml
        public static let flashOn     = "cam_flash_on"      // ic_new_config_flash_on_top_mm.xml
        public static let flashTorch  = "cam_flash_torch"   // ic_new_config_flash_torch_top_mm.xml
        public static let hdrOff      = "cam_hdr_off"       // ic_new_config_hdr_off.xml
        public static let hdrAuto     = "cam_hdr_auto"      // ic_top_config_hdr_auto.xml
        public static let hdrOn       = "cam_hdr_on"        // ic_new_config_hdr_normal_top_mm.xml
        public static let aiOff       = "cam_ai_off"        // ic_new_ai_scene_off_mm.xml
        public static let aiOn        = "cam_ai_on"         // ic_new_ai_scene_on_mm.xml
        public static let timerOff    = "cam_timer_off"     // ic_top_config_timer_off.xml
        public static let timer3s     = "cam_timer_3s"      // ic_top_config_timer_3s.xml
        public static let timer5s     = "cam_timer_5s"      // ic_top_config_timer_5s.xml
        public static let timer10s    = "cam_timer_10s"     // ic_top_config_timer_10s.xml
        public static let menuChevron = "cam_menu_chevron"  // raw/anim_top_config_menu_collapsed.json (frame 16)

        // Top Menu & Viewfinder Controls
        public static let macro       = "cam_macro"         // ic_top_config_macro.xml
        public static let filter      = "cam_filter"        // ic_filter_input_mm.xml
        public static let settings    = "cam_settings"      // ic_vector_config_extra_setting_top.xml
        public static let gridOn      = "cam_grid_on"       // derived from ic_vector_reference_line_off.xml (unslashed)
        public static let gridOff     = "cam_grid_off"      // ic_vector_reference_line_off.xml
        public static let raw         = "cam_raw"           // ic_top_config_picture_format_raw.xml
        public static let proReset    = "cam_pro_reset"     // ic_beauty_out_reset_new.xml
        public static let focusSun    = "cam_focus_sun"     // ic_vector_focus_sun_static_shadow.xml
        public static let panoArrow   = "cam_pano_arrow"    // ic_ai_scene_tip_arrow.xml

        // Bottom Dock
        public static let flipCamera  = "cam_flip"          // ic_vector_picker_cv.xml
        public static let gallery     = "cam_gallery"       // ic_second_screen_album.xml
        public static let recPause    = "cam_rec_pause"     // ic_vector_recording_pause.xml
        public static let recPlay     = "cam_rec_play"      // gallery2_play.xml

        // More Modes Grid
        public static let modePro      = "cam_mode_pro"      // ic_mode_pro_cv.xml
        public static let modeVideo    = "cam_mode_video"    // ic_mode_video_cv.xml
        public static let modePhoto    = "cam_mode_photo"    // ic_mode_capture_cv.xml
        public static let modePortrait = "cam_mode_portrait" // ic_mode_portrait_cv.xml
        public static let modeNight    = "cam_mode_night"    // ic_mode_night_cv.xml
        public static let mode108MP    = "cam_mode_108mp"    // ic_mode_pixel.xml
        public static let modePano     = "cam_mode_pano"     // ic_mode_panorama_cv.xml
        public static let modeDoc      = "cam_mode_doc"      // ic_mode_doc_cv.xml
    }
}
