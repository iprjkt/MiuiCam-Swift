import AVFoundation
import AVKit
import SwiftUI
import UIKit

/// Root HyperOS Camera v1.1.0 View:
/// - Back layer of root `ZStack`: full-width live camera preview driven strictly by `state.aspectRatio`
///   (`3:4` framed between solid black bars, `9:16` extending edge-to-edge behind translucent `BottomControls`,
///   `1:1` center square with black bars, `Full` edge-to-edge) with animated `.spring(response: 0.35, dampingFraction: 0.85)`.
/// - HyperOS Viewfinder Blur Mask (`isSwitchingMode`, radius 38pt) prevents black flash during mode/aspect switches.
/// - 100% authentic `MiuiCamera.apk` SVG/PDF template icons, zero SF Symbols, zero duplicate home indicator bar.
public struct CameraRootView: View {
    @ObservedObject var state: CameraState
    @State private var pinchBaseZoom: CGFloat = 1.0
    @State private var isPinching: Bool = false
    @State private var evDragStartValue: Double? = nil
    @State private var lastEvQuantized: Double = 0.0

    public init(state: CameraState) {
        self.state = state
    }

    private let filterOptions: [String] = ["Original", "Positive", "Negative", "Vivid", "Natural", "B&W"]

    public var body: some View {
        GeometryReader { rootGeo in
            let screenW = rootGeo.size.width
            let screenH = rootGeo.size.height
            let topChromeH = DesignTokens.TopBar.statusStripHeight + DesignTokens.TopBar.height
            let bottomBarEstimatedH: CGFloat = state.mode.supportsProControls ? 228 : 168
            let midAvailableH = max(240, screenH - topChromeH - bottomBarEstimatedH)
            let previewFrame = computedPreviewRect(
                screenW: screenW,
                screenH: screenH,
                topChromeH: topChromeH,
                midAvailableH: midAvailableH
            )

            ZStack(alignment: .top) {
                DesignTokens.Colors.canvasBlack.ignoresSafeArea()

                // MARK: Back Layer — Full-Width Aspect-Driven Live Preview + Blur Mask
                ZStack {
                    state.backend.previewView
                        .blur(radius: state.isSwitchingMode ? 38 : 0, opaque: true)
                        .animation(DesignTokens.Motion.blurReveal, value: state.isSwitchingMode)

                    // Subtle veil during blur reveal so transitions feel silky without black flash
                    Color.black
                        .opacity(state.isSwitchingMode ? 0.18 : 0.0)
                        .allowsHitTesting(false)
                        .animation(DesignTokens.Motion.blurReveal, value: state.isSwitchingMode)

                    if state.gridEnabled {
                        RuleOfThirdsGrid()
                    }

                    if state.mode == .panorama {
                        panoramaGuideOverlay
                    }

                    if let pt = state.focusPoint {
                        FocusBracketView(
                            normalizedPoint: pt,
                            containerSize: previewFrame.size,
                            exposureBiasEV: state.focusExposureOffset
                        )
                    }

                    if state.showShutterFlash {
                        Color.black.opacity(0.75)
                    }
                }
                .frame(width: previewFrame.width, height: previewFrame.height)
                .clipped()
                .offset(y: previewFrame.minY)
                .animation(DesignTokens.Motion.aspectRatioMorph, value: state.aspectRatio)
                .contentShape(Rectangle())
                .gesture(viewfinderTapGesture(in: previewFrame))
                .simultaneousGesture(viewfinderPinchGesture)
                .simultaneousGesture(viewfinderModeSwipeGesture)
                .zIndex(1)

                // MARK: Foreground Chrome (Top Bar + Floating Viewfinder Controls + Bottom Controls)
                VStack(spacing: 0) {
                    CameraStatusBar(state: state)
                    TopControlBar(state: state)

                    // Viewfinder interactive overlay region (always sits above BottomControls)
                    ZStack(alignment: .bottom) {
                        VStack {
                            if state.isRecording {
                                recordingTimerPill
                                    .padding(.top, 10)
                            } else if let banner = state.statusBanner {
                                Text(banner)
                                    .font(DesignTokens.Typography.miSans(size: 12.5, weight: .semibold))
                                    .foregroundColor(DesignTokens.Colors.accentActive)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(DesignTokens.Colors.capsuleTipBackground))
                                    .padding(.top, 10)
                                    .transition(.opacity)
                            }
                            Spacer()
                        }

                        // Contextual Filters / Beautify Tray (Screenshots 3 & 4)
                        if state.showFilterTray && !state.zoomExpanded && state.activeOverlay == .none {
                            filterTrayView
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                                .padding(.bottom, 10)
                        }

                        // Zoom Pill / Expanded ZoomArcDial stay visible & interactive while recording Video
                        if !state.showFilterTray && !state.showExposureSlider {
                            viewfinderBottomControls
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Bottom Controls: solid #000000 for 3:4 & 1:1; translucent gradient scrim for 9:16 & Full
                    bottomControls
                }
                .zIndex(10)

                // MARK: Floating Quick Settings Card (`overlays.quickSettings`)
                if state.activeOverlay == .quickSettings {
                    ZStack(alignment: .top) {
                        DesignTokens.Colors.modalScrim
                            .ignoresSafeArea()
                            .onTapGesture { state.dismissOverlay() }

                        QuickSettingsFloatingCard(state: state)
                            .frame(height: min(screenH * 0.58, 470))
                            .padding(.top, topChromeH + 10)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    .zIndex(35)
                }

                // MARK: Full-Width More Modes Bottom Sheet (`overlays.moreModes`)
                if state.activeOverlay == .moreModes {
                    moreModesOverlay(totalHeight: screenH)
                        .zIndex(40)
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBar(hidden: true)
        .onAppear { state.onAppear() }
        .onDisappear { state.onDisappear() }
        .sheet(isPresented: $state.showGallerySheet) {
            GalleryReviewSheet(state: state)
        }
        .sheet(isPresented: $state.showSettingsSheet) {
            CameraSettingsSheet(state: state)
        }
    }

    // MARK: - Strict Aspect-Ratio Preview Framing (Driven by `aspectRatio`, NOT `mode`)

    private func computedPreviewRect(
        screenW: CGFloat,
        screenH: CGFloat,
        topChromeH: CGFloat,
        midAvailableH: CGFloat
    ) -> CGRect {
        switch state.aspectRatio {
        case .fourByThree:
            // Framed strictly between TopBar and BottomControls (solid black chrome on both bars)
            let h = min(screenW * (4.0 / 3.0), midAvailableH)
            let y = topChromeH + max(0, (midAvailableH - h) * 0.5)
            return CGRect(x: 0, y: y, width: screenW, height: h)

        case .sixteenByNine:
            // Extends full width downward underneath ModeCarousel and ShutterRow
            let maxH = max(midAvailableH, screenH - topChromeH)
            let h = min(screenW * (16.0 / 9.0), maxH)
            return CGRect(x: 0, y: topChromeH, width: screenW, height: h)

        case .square:
            // Center-framed 1:1 square with solid black bars above and below
            let side = min(screenW, midAvailableH)
            let y = topChromeH + max(0, (midAvailableH - side) * 0.5)
            return CGRect(x: 0, y: y, width: screenW, height: side)

        case .full:
            // Full edge-to-edge live feed
            return CGRect(x: 0, y: 0, width: screenW, height: screenH)
        }
    }

    // MARK: - Viewfinder Bottom Controls (Collapsed Pill + Buttons OR Expanded Full-Width ZoomArcDial)

    private var viewfinderBottomControls: some View {
        ZStack(alignment: .bottom) {
            if state.activeOverlay == .none {
                ZStack(alignment: .bottom) {
                    // Bottom-center: Zoom Preset Pill (`1×` `2` `3`)
                    if !state.activeZoomPresets.isEmpty && state.mode != .panorama && state.mode != .ultraHD {
                        ZoomSelector(state: state)
                    }

                    // Side utility buttons (EV, Macro lens switch, Filters) hide during active recording
                    if !state.isRecording {
                        HStack(alignment: .bottom) {
                            // Bottom-left: Authentic APK `cam_ev` (`±` circle)
                            Button(action: {
                                state.hapticLight()
                                withAnimation(DesignTokens.Motion.controlToggle) {
                                    state.showFilterTray = false
                                    state.showExposureSlider.toggle()
                                }
                            }) {
                                ZStack {
                                    HyperOSGlassSurface(
                                        shape: Circle(),
                                        enableLiveBlur: state.enableLiveBlur,
                                        material: .ultraThinMaterial,
                                        darkTintOpacity: 0.32,
                                        fallbackColor: DesignTokens.Colors.surfaceFloating
                                    )
                                    .frame(
                                        width: DesignTokens.ZoomPill.sideActionDiameter,
                                        height: DesignTokens.ZoomPill.sideActionDiameter
                                    )
                                    CamVectorIcon(
                                        DesignTokens.Icons.ev,
                                        size: 28,
                                        color: abs(state.proParams.exposureBiasEV) >= 0.05
                                            ? DesignTokens.Colors.accentActive
                                            : DesignTokens.Colors.textPrimary
                                    )
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Exposure compensation")

                            Spacer()

                            // Bottom-right vertical stack: Authentic APK `cam_glens` + `cam_filter`
                            VStack(spacing: 12) {
                                if state.capabilities.supportsMacroLens && state.position == .rear {
                                    Button(action: { state.toggleMacroLens() }) {
                                        ZStack {
                                            HyperOSGlassSurface(
                                                shape: Circle(),
                                                enableLiveBlur: state.enableLiveBlur,
                                                material: .ultraThinMaterial,
                                                darkTintOpacity: 0.32,
                                                fallbackColor: DesignTokens.Colors.surfaceFloating
                                            )
                                            .frame(
                                                width: DesignTokens.ZoomPill.sideActionDiameter,
                                                height: DesignTokens.ZoomPill.sideActionDiameter
                                            )
                                            CamVectorIcon(
                                                DesignTokens.Icons.glens,
                                                size: 26,
                                                color: state.lens == .macro
                                                    ? DesignTokens.Colors.accentActive
                                                    : DesignTokens.Colors.textPrimary
                                            )
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Toggle Macro Lens")
                                }

                                Button(action: {
                                    state.hapticLight()
                                    withAnimation(DesignTokens.Motion.controlToggle) {
                                        state.showExposureSlider = false
                                        state.showFilterTray.toggle()
                                    }
                                }) {
                                    ZStack {
                                        HyperOSGlassSurface(
                                            shape: Circle(),
                                            enableLiveBlur: state.enableLiveBlur,
                                            material: .ultraThinMaterial,
                                            darkTintOpacity: 0.32,
                                            fallbackColor: DesignTokens.Colors.surfaceFloating
                                        )
                                        .frame(
                                            width: DesignTokens.ZoomPill.sideActionDiameter,
                                            height: DesignTokens.ZoomPill.sideActionDiameter
                                        )
                                        CamVectorIcon(
                                            DesignTokens.Icons.filter,
                                            size: 22,
                                            color: state.selectedFilterName != "Original"
                                                ? DesignTokens.Colors.accentActive
                                                : DesignTokens.Colors.textPrimary
                                        )
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Filters")
                            }
                        }
                        .padding(.horizontal, DesignTokens.TopBar.horizontalPadding)
                        .transition(.opacity)
                    }
                }
                .padding(.bottom, 14)
                .opacity(state.zoomExpanded ? 0.0 : 1.0)
                .allowsHitTesting(!state.zoomExpanded)
            }

            if state.zoomExpanded {
                ZoomArcDial(state: state)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    // MARK: - HyperOS EV Tick Ruler (Screenshot 5) & Filter Strip (Screenshots 3 & 4)

    private var evRulerBottomTray: some View {
        let evNorm = (state.proParams.exposureBiasEV + 2.0) / 4.0 // 0.0 (-2.0EV) .. 1.0 (+2.0EV)
        return HStack(spacing: 12) {
            Button(action: {
                state.hapticLight()
                withAnimation(DesignTokens.Motion.controlToggle) {
                    state.updateProParameters { $0.exposureBiasEV = 0.0 }
                }
            }) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.surfaceCircleBtn)
                        .frame(width: 36, height: 36)
                    CamVectorIcon(DesignTokens.Icons.proReset, size: 20, color: DesignTokens.Colors.textPrimary)
                }
            }
            .buttonStyle(.plain)

            VStack(spacing: 6) {
                // Crisp full-opacity active EV readout centered above the amber indicator
                HStack {
                    Text("-2.0")
                        .font(DesignTokens.Typography.miSans(size: 11, weight: .medium, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.textSecondary.opacity(0.75))
                    Spacer()
                    Text(abs(state.proParams.exposureBiasEV) < 0.05 ? "0" : String(format: "%+.1f", state.proParams.exposureBiasEV))
                        .font(DesignTokens.Typography.miSans(size: 14, weight: .semibold, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    Spacer()
                    Text("+2.0")
                        .font(DesignTokens.Typography.miSans(size: 11, weight: .medium, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.textSecondary.opacity(0.75))
                }

                // Full-width responsive EV Tick Ruler: drag from ANY point or tap anywhere
                GeometryReader { geo in
                    let rulerW = max(120, geo.size.width)
                    let shift = (CGFloat(evNorm) - 0.5) * (rulerW * 0.55)
                    ZStack {
                        // White tick marks with horizontal edge-fade gradient mask
                        HStack(spacing: 0) {
                            ForEach(0..<37, id: \.self) { i in
                                let isMajor = (i % 6 == 0)
                                Rectangle()
                                    .fill(DesignTokens.Colors.textPrimary.opacity(isMajor ? 0.88 : 0.45))
                                    .frame(width: isMajor ? 1.4 : 1.0, height: isMajor ? 15 : 10)
                                if i < 36 { Spacer(minLength: 0) }
                            }
                        }
                        .frame(width: rulerW * 1.15)
                        .offset(x: shift)
                        .frame(width: rulerW, height: 40)
                        .clipped()
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .black, location: 0.15),
                                    .init(color: .black, location: 0.85),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )

                        // Fixed crisp center amber indicator tick (outside fade mask, 100% opacity)
                        Capsule()
                            .fill(DesignTokens.Colors.accentActive)
                            .frame(width: 2.2, height: 22)
                    }
                    .frame(width: rulerW, height: 44)
                    .contentShape(Rectangle())
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if evDragStartValue == nil {
                                    evDragStartValue = state.proParams.exposureBiasEV
                                    lastEvQuantized = state.proParams.exposureBiasEV
                                }
                                let base = evDragStartValue ?? state.proParams.exposureBiasEV
                                let span = max(130.0, rulerW * 0.72)
                                let raw = base + Double(value.translation.width / span) * 4.0
                                let clamped = min(2.0, max(-2.0, raw))
                                let snapped = (clamped * 3.0).rounded() / 3.0
                                let q = abs(snapped) < 0.05 ? 0.0 : snapped
                                if abs(q - lastEvQuantized) >= 0.1 {
                                    lastEvQuantized = q
                                    state.hapticLight()
                                }
                                state.updateProParameters { $0.exposureBiasEV = q }
                            }
                            .onEnded { value in
                                // Support direct tap anywhere along the ruler to jump to that EV
                                if abs(value.translation.width) < 4.0 {
                                    let frac = min(1.0, max(0.0, value.location.x / rulerW))
                                    let raw = -2.0 + Double(frac) * 4.0
                                    let snapped = (raw * 3.0).rounded() / 3.0
                                    let q = abs(snapped) < 0.05 ? 0.0 : snapped
                                    state.hapticLight()
                                    withAnimation(DesignTokens.Motion.controlToggle) {
                                        state.updateProParameters { $0.exposureBiasEV = q }
                                    }
                                }
                                evDragStartValue = nil
                            }
                    )
                }
                .frame(height: 44)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
    }

    private var filterTrayView: some View {
        VStack(spacing: 10) {
            Text("Filters")
                .font(DesignTokens.Typography.miSans(size: 13.5, weight: .semibold))
                .foregroundColor(DesignTokens.Colors.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(filterOptions, id: \.self) { name in
                        let selected = (state.selectedFilterName == name)
                        Button(action: {
                            state.hapticLight()
                            state.selectedFilterName = name
                        }) {
                            VStack(spacing: 6) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(filterSwatchGradient(for: name))
                                        .frame(width: 56, height: 56)
                                    if name == "Original" {
                                        CamVectorIcon(DesignTokens.Icons.beautyOff, size: 22, color: DesignTokens.Colors.textPrimary)
                                    }
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(selected ? DesignTokens.Colors.textPrimary : Color.clear, lineWidth: 2.0)
                                )

                                Text(name)
                                    .font(DesignTokens.Typography.miSans(size: 11, weight: selected ? .semibold : .regular))
                                    .foregroundColor(selected ? DesignTokens.Colors.textPrimary : DesignTokens.Colors.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }
        }
    }

    private func filterSwatchGradient(for name: String) -> LinearGradient {
        switch name {
        case "Positive":
            return LinearGradient(colors: [Color(red: 0.35, green: 0.72, blue: 0.78), Color(red: 0.85, green: 0.45, blue: 0.22)], startPoint: .top, endPoint: .bottom)
        case "Negative":
            return LinearGradient(colors: [Color(red: 0.30, green: 0.65, blue: 0.74), Color(red: 0.82, green: 0.56, blue: 0.34)], startPoint: .top, endPoint: .bottom)
        case "Vivid":
            return LinearGradient(colors: [Color(red: 0.24, green: 0.70, blue: 0.90), Color(red: 0.96, green: 0.68, blue: 0.14)], startPoint: .top, endPoint: .bottom)
        case "Natural":
            return LinearGradient(colors: [Color(red: 0.46, green: 0.66, blue: 0.68), Color(red: 0.76, green: 0.64, blue: 0.46)], startPoint: .top, endPoint: .bottom)
        case "B&W":
            return LinearGradient(colors: [Color.gray, Color(white: 0.18)], startPoint: .top, endPoint: .bottom)
        default:
            return LinearGradient(colors: [Color(white: 0.24), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
        }
    }

    // MARK: - Bottom Controls (Solid Black in 3:4 & 1:1; Transparent Gradient Scrim in 9:16 & Full)

    private var bottomControls: some View {
        VStack(spacing: 14) {
            if state.showExposureSlider {
                evRulerBottomTray
                    .transition(.opacity)
            } else {
                if state.mode.supportsProControls {
                    ProControlsBar(state: state)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                ModeCarousel(state: state) {
                    state.openMoreModes()
                }
            }

            ShutterButton(state: state)
        }
        .padding(.top, 12)
        .padding(.bottom, DesignTokens.BottomDock.bottomSafeMargin)
        .background(
            Group {
                if state.usesTranslucentBottomChrome {
                    LinearGradient(
                        colors: [Color.black.opacity(0.0), Color.black.opacity(0.45), Color.black.opacity(0.65)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    DesignTokens.Colors.canvasBlack
                        .ignoresSafeArea(edges: .bottom)
                }
            }
            .animation(DesignTokens.Motion.aspectRatioMorph, value: state.usesTranslucentBottomChrome)
        )
    }

    // MARK: - More Modes Bottom Sheet (Screenshot 1: Circular Dark Tiles + Authentic APK Icons)

    private func moreModesOverlay(totalHeight: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            DesignTokens.Colors.modalScrim
                .ignoresSafeArea()
                .onTapGesture { state.dismissOverlay() }

            VStack(spacing: 18) {
                Capsule()
                    .fill(DesignTokens.Colors.gestureIndicator)
                    .frame(
                        width: DesignTokens.ModeBar.dragBarWidth,
                        height: DesignTokens.ModeBar.dragBarHeight
                    )
                    .padding(.top, 12)

                let cols = [
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14)
                ]

                LazyVGrid(columns: cols, spacing: 22) {
                    ForEach(CameraMode.moreSheetModes) { item in
                        let selected = (item == state.mode)
                        Button(action: { state.selectMode(item) }) {
                            VStack(spacing: 10) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            selected
                                                ? DesignTokens.Colors.accentActive.opacity(0.22)
                                                : DesignTokens.Colors.sheetCircleTile
                                        )
                                        .frame(width: 58, height: 58)

                                    CamVectorIcon(
                                        item.iconAssetName,
                                        size: 30,
                                        color: selected
                                            ? DesignTokens.Colors.accentActive
                                            : DesignTokens.Colors.textPrimary
                                    )
                                }

                                HStack(spacing: 4) {
                                    Text(item.rawValue)
                                        .font(DesignTokens.Typography.miSans(size: 12.5, weight: selected ? .semibold : .medium))
                                        .foregroundColor(
                                            selected
                                                ? DesignTokens.Colors.accentActive
                                                : DesignTokens.Colors.textPrimary.opacity(0.92)
                                        )
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.85)

                                    if item.isDownloadableBadge {
                                        CamVectorIcon(
                                            DesignTokens.Icons.modeDownload,
                                            size: 12,
                                            color: DesignTokens.Colors.textSecondary
                                        )
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }

                    // 9th item: Edit (`cam_mode_edit`)
                    Button(action: {
                        state.dismissOverlay()
                        state.showTransientBanner("Mode layout locked")
                    }) {
                        VStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(DesignTokens.Colors.sheetCircleTile)
                                    .frame(width: 58, height: 58)
                                CamVectorIcon(
                                    DesignTokens.Icons.modeEdit,
                                    size: 28,
                                    color: DesignTokens.Colors.textPrimary
                                )
                            }
                            Text("Edit")
                                .font(DesignTokens.Typography.miSans(size: 12.5, weight: .medium))
                                .foregroundColor(DesignTokens.Colors.textPrimary.opacity(0.92))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, DesignTokens.ModeBar.moreModesGridPadding)

                Spacer(minLength: 18)
            }
            .frame(maxWidth: .infinity)
            .frame(height: max(390, totalHeight * 0.50))
            .background(
                HyperOSGlassSurface(
                    shape: TopRoundedSheetShape(topRadius: DesignTokens.Radius.sheetTop),
                    enableLiveBlur: state.enableLiveBlur,
                    material: .thinMaterial,
                    darkTintOpacity: 0.48,
                    fallbackColor: DesignTokens.Colors.surfaceSheet
                )
            )
            .clipShape(TopRoundedSheetShape(topRadius: DesignTokens.Radius.sheetTop))
            .gesture(
                DragGesture(minimumDistance: 20)
                    .onEnded { value in
                        if value.translation.height > 32 {
                            state.dismissOverlay()
                        }
                    }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: - Overlays & Gestures

    private var recordingTimerPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(state.isRecordingPaused ? DesignTokens.Colors.accentAmber : DesignTokens.Colors.recordRed)
                .frame(width: 8, height: 8)
            Text(state.formattedRecordingTime)
                .font(DesignTokens.Typography.timerBadge)
                .foregroundColor(DesignTokens.Colors.textPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(DesignTokens.Colors.capsuleTipBackground))
    }

    private var panoramaGuideOverlay: some View {
        VStack {
            Spacer()
            ZStack {
                Rectangle()
                    .fill(DesignTokens.Colors.capsuleTipBackground)
                    .frame(height: 54)
                Rectangle()
                    .fill(DesignTokens.Colors.accentActive.opacity(0.85))
                    .frame(height: 1.5)
                CamVectorIcon(
                    DesignTokens.Icons.panoArrow,
                    size: 22,
                    color: DesignTokens.Colors.accentActive
                )
            }
            .padding(.horizontal, 24)
            Spacer()
        }
    }

    private func viewfinderTapGesture(in rect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onEnded { value in
                let dx = abs(value.translation.width)
                let dy = abs(value.translation.height)
                guard dx < 8, dy < 8, rect.width > 0, rect.height > 0 else { return }
                let norm = CGPoint(
                    x: min(max(value.location.x / rect.width, 0.0), 1.0),
                    y: min(max(value.location.y / rect.height, 0.0), 1.0)
                )
                state.handleTapToFocus(normalizedPoint: norm)
            }
    }

    private var viewfinderPinchGesture: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                if !isPinching {
                    isPinching = true
                    pinchBaseZoom = state.zoomFactor
                    state.setZoomExpanded(true)
                }
                state.cancelZoomAutoCollapse()
                state.setZoom(pinchBaseZoom * scale)
            }
            .onEnded { _ in
                isPinching = false
                state.scheduleZoomAutoCollapse(delay: 1.0)
            }
    }

    private var viewfinderModeSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 44)
            .onEnded { value in
                guard !state.isRecording, !state.zoomExpanded else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if dy > 56 && abs(dy) > abs(dx) * 1.4 {
                    state.toggleQuickSettings()
                    return
                }
                if dy < -56 && abs(dy) > abs(dx) * 1.4 {
                    state.openMoreModes()
                    return
                }
                guard abs(dx) > abs(dy) * 1.4, abs(dx) > 52 else { return }
                state.stepMode(delta: dx < 0 ? 1 : -1)
            }
    }
}

// MARK: - iOS 16.5 Top-Only Continuous Rounded Sheet Shape

private struct TopRoundedSheetShape: Shape {
    let topRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(topRadius, min(rect.width, rect.height) * 0.5)
        let uiPath = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: [.topLeft, .topRight],
            cornerRadii: CGSize(width: r, height: r)
        )
        return Path(uiPath.cgPath)
    }
}

// MARK: - HyperOS 4-Corner Focus Bracket (Screenshot 5) & Rule-of-Thirds Grid

private struct RuleOfThirdsGrid: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                for i in 1...2 {
                    let x = w * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: h))
                    let y = h * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: w, y: y))
                }
            }
            .stroke(Color.white.opacity(0.28), lineWidth: 0.75)
        }
        .allowsHitTesting(false)
    }
}

private struct FocusBracketView: View {
    let normalizedPoint: CGPoint
    let containerSize: CGSize
    let exposureBiasEV: Double

    var body: some View {
        let px = normalizedPoint.x * containerSize.width
        let py = normalizedPoint.y * containerSize.height
        let s = DesignTokens.FocusReticle.reticleDiameter
        let arm: CGFloat = 14

        HStack(spacing: 8) {
            Path { p in
                // Top-left
                p.move(to: CGPoint(x: 0, y: arm)); p.addLine(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: arm, y: 0))
                // Top-right
                p.move(to: CGPoint(x: s - arm, y: 0)); p.addLine(to: CGPoint(x: s, y: 0)); p.addLine(to: CGPoint(x: s, y: arm))
                // Bottom-right
                p.move(to: CGPoint(x: s, y: s - arm)); p.addLine(to: CGPoint(x: s, y: s)); p.addLine(to: CGPoint(x: s - arm, y: s))
                // Bottom-left
                p.move(to: CGPoint(x: arm, y: s)); p.addLine(to: CGPoint(x: 0, y: s)); p.addLine(to: CGPoint(x: 0, y: s - arm))
            }
            .stroke(DesignTokens.Colors.accentActive, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            .frame(width: s, height: s)

            VStack(spacing: 2) {
                CamVectorIcon(
                    DesignTokens.Icons.focusSun,
                    size: DesignTokens.FocusReticle.sunIconSize,
                    color: DesignTokens.Colors.accentActive
                )
                if abs(exposureBiasEV) >= 0.05 {
                    Text(String(format: "%+.1f", exposureBiasEV))
                        .font(DesignTokens.Typography.miSans(size: 10, weight: .semibold, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.accentActive)
                }
            }
        }
        .position(x: min(max(px, 48), max(48, containerSize.width - 48)),
                  y: min(max(py, 48), max(48, containerSize.height - 48)))
        .allowsHitTesting(false)
    }
}

// MARK: - Lightweight Gallery & Settings Sheets

private struct GalleryReviewSheet: View {
    @ObservedObject var state: CameraState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedItem: CapturedMediaItem? = nil

    var body: some View {
        NavigationView {
            ZStack {
                DesignTokens.Colors.canvasBlack.ignoresSafeArea()
                if state.capturedItems.isEmpty {
                    VStack(spacing: 12) {
                        CamVectorIcon(
                            DesignTokens.Icons.gallery,
                            size: 40,
                            color: DesignTokens.Colors.textMuted48
                        )
                        Text("No Captures Yet")
                            .font(DesignTokens.Typography.miSans(size: 16, weight: .semibold))
                            .foregroundColor(DesignTokens.Colors.textPrimary)
                        Text("Captured photos and videos appear here and are saved automatically to Photos.")
                            .font(DesignTokens.Typography.miSans(size: 13, weight: .regular))
                            .foregroundColor(DesignTokens.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else {
                    List(state.capturedItems) { item in
                        Button(action: { selectedItem = item }) {
                            HStack(spacing: 12) {
                                ZStack {
                                    if let cg = item.thumbnailImage {
                                        Image(decorative: cg, scale: 1.0)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 56, height: 56)
                                            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.thumbnail, style: .continuous))
                                    } else {
                                        RoundedRectangle(cornerRadius: DesignTokens.Radius.thumbnail, style: .continuous)
                                            .fill(DesignTokens.Colors.surfaceCircleBtn)
                                            .frame(width: 56, height: 56)
                                    }
                                    if item.mode.isVideoMode {
                                        Circle()
                                            .fill(Color.black.opacity(0.55))
                                            .frame(width: 24, height: 24)
                                        CamVectorIcon(
                                            DesignTokens.Icons.recPlay,
                                            size: 12,
                                            color: DesignTokens.Colors.textPrimary
                                        )
                                    }
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.summary)
                                        .font(DesignTokens.Typography.miSans(size: 13.5, weight: .semibold))
                                        .foregroundColor(DesignTokens.Colors.textPrimary)
                                    if let url = item.fileURL {
                                        Text(url.lastPathComponent)
                                            .font(DesignTokens.Typography.miSans(size: 11, weight: .regular, monospacedDigits: true))
                                            .foregroundColor(DesignTokens.Colors.textMuted48)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(DesignTokens.Colors.miuixSurfaceContainer)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Captures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(DesignTokens.Typography.miSans(size: 15, weight: .semibold))
                        .foregroundColor(DesignTokens.Colors.accentActive)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $selectedItem) { item in
            MediaDetailViewer(item: item)
        }
    }
}

private struct MediaDetailViewer: View {
    let item: CapturedMediaItem
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer? = nil

    var body: some View {
        NavigationView {
            ZStack {
                DesignTokens.Colors.canvasBlack.ignoresSafeArea()
                if item.mode.isVideoMode, let url = item.fileURL, FileManager.default.fileExists(atPath: url.path) {
                    if let player {
                        VideoPlayer(player: player)
                            .ignoresSafeArea(edges: .bottom)
                    }
                } else if let cg = item.thumbnailImage {
                    Image(decorative: cg, scale: 1.0)
                        .resizable()
                        .scaledToFit()
                }
            }
            .navigationTitle(item.summary)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(DesignTokens.Typography.miSans(size: 15, weight: .semibold))
                        .foregroundColor(DesignTokens.Colors.accentActive)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if item.mode.isVideoMode, let url = item.fileURL {
                let p = AVPlayer(url: url)
                player = p
                p.play()
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

private struct CameraSettingsSheet: View {
    @ObservedObject var state: CameraState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Backend & Hardware").font(DesignTokens.Typography.miSans(size: 12, weight: .medium))) {
                    row("Active Backend", state.capabilities.kind.rawValue)
                    row("Sensor Pipeline", state.capabilities.sensorDescription)
                    row("Max Main Zoom", "\(Int(state.capabilities.maxZoom))×")
                    row("Endpoint", state.capabilities.diagnosticsEndpoint)
                }

                Section(header: Text("Interface & Rendering").font(DesignTokens.Typography.miSans(size: 12, weight: .medium))) {
                    Toggle("Frosted Material Blur", isOn: $state.enableLiveBlur)
                    Toggle("Rule-of-Thirds Grid", isOn: $state.gridEnabled)
                    Toggle("AI Scene Detection", isOn: $state.aiEnabled)
                    Toggle("Watermark", isOn: $state.watermarkEnabled)
                    Toggle("Pro RAW10 Capture", isOn: Binding(
                        get: { state.proParams.rawCaptureEnabled },
                        set: { enabled in state.updateProParameters { $0.rawCaptureEnabled = enabled } }
                    ))
                }
            }
            .navigationTitle("Camera Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(DesignTokens.Typography.miSans(size: 15, weight: .semibold))
                        .foregroundColor(DesignTokens.Colors.accentActive)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(DesignTokens.Typography.miSans(size: 14, weight: .regular))
            Spacer()
            Text(value)
                .font(DesignTokens.Typography.miSans(size: 12, weight: .medium, monospacedDigits: true))
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }
}
